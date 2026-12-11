import asyncio
import logging
from datetime import datetime, timezone
from typing import Dict, Any, Optional

from bson import ObjectId
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel

from app.database import (
    users_collection,
    students_collection,
    verification_documents_collection,
    get_grid_fs,
)
from app.dependencies import require_role
from app.services.push_notification_service import notify

logger = logging.getLogger("talentloq.recruiter_documents")

router = APIRouter(prefix="/recruiter", tags=["Recruiter Document Verification"])


class DocumentApproveRequest(BaseModel):
    extracted_fields: Dict[str, Any]
    notes: Optional[str] = None


class DocumentRejectRequest(BaseModel):
    reason: str


@router.get("/documents/pending-review")
async def get_pending_review_documents(
    token_payload: dict = Depends(require_role("recruiter")),
):
    """
    GET /recruiter/documents/pending-review
    Returns all academic documents queued for manual coordinator review (MANUAL_REVIEW / REVIEW_REQUIRED).
    Enriched with candidate profile info.
    """
    cursor = verification_documents_collection.find({
        "processing_status": {"$in": ["MANUAL_REVIEW", "REVIEW_REQUIRED"]}
    }).sort("uploaded_at", -1)
    docs = await cursor.to_list(length=100)

    results = []
    for doc in docs:
        sid = doc.get("student_id") or doc.get("user_id")
        student = None
        if sid:
            student = await students_collection.find_one({
                "$or": [{"student_id": sid}, {"user_id": sid}, {"email": sid}]
            })
            if not student:
                student = await users_collection.find_one({"$or": [{"user_id": sid}, {"email": sid}]})

        results.append({
            "document_id": doc.get("document_id"),
            "student_id": sid,
            "student_name": (student.get("full_name") if student else None) or "Candidate",
            "email": (student.get("email") if student else None) or "",
            "university": (student.get("university") if student else "GSFC University"),
            "document_type": doc.get("document_type") or doc.get("target_type") or "DOCUMENT",
            "target_type": doc.get("target_type"),
            "filename": doc.get("filename", "document.pdf"),
            "file_url": doc.get("file_url", ""),
            "processing_status": doc.get("processing_status"),
            "ocr_confidence": doc.get("ocr_confidence", 0.0),
            "validation_errors": doc.get("validation_errors", []),
            "warnings": doc.get("warnings", []),
            "uploaded_at": doc.get("uploaded_at"),
            "extracted_data": doc.get("extracted_data", {}),
        })

    return {"pending_documents": results, "total_count": len(results)}


@router.post("/documents/{document_id}/ai-extract")
async def ai_extract_document_for_recruiter(
    document_id: str,
    token_payload: dict = Depends(require_role("recruiter")),
):
    """
    POST /recruiter/documents/{document_id}/ai-extract
    Triggers Gemini Multimodal Vision from recruiter side to extract academic fields
    from a problematic or manual-review document stored in GridFS.
    """
    from app.document_detection.gemini_extractor import GeminiDocumentExtractor

    doc = await verification_documents_collection.find_one({"document_id": document_id})
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found.")

    grid_file_id = doc.get("grid_file_id")
    if not grid_file_id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Document file binary not found in storage.")

    try:
        grid_out = await get_grid_fs().open_download_stream(ObjectId(grid_file_id))
        file_bytes = await grid_out.read()
    except Exception as e:
        logger.error(f"Failed to read GridFS file {grid_file_id}: {e}")
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=f"Storage read error: {e}")

    filename = doc.get("filename", "document.pdf")
    doc_type = (doc.get("target_type") or doc.get("document_type") or "").upper()

    extractor_map = {
        "TENTH": GeminiDocumentExtractor.extract_tenth_marksheet,
        "UG": GeminiDocumentExtractor.extract_ug_marksheet,
        "RESUME": GeminiDocumentExtractor.extract_resume,
    }
    if "TWELFTH" in doc_type or "DIPLOMA" in doc_type:
        extractor_fn = GeminiDocumentExtractor.extract_twelfth_or_diploma
    else:
        extractor_fn = next(
            (fn for key, fn in extractor_map.items() if key in doc_type),
            GeminiDocumentExtractor.extract_ug_marksheet,
        )

    try:
        ai_data = await asyncio.to_thread(extractor_fn, file_bytes=file_bytes, filename=filename)
    except Exception as e:
        logger.error(f"Gemini AI Vision extraction failed: {e}")
        raise HTTPException(status_code=status.HTTP_502_BAD_GATEWAY, detail=f"AI Vision extraction error: {e}")

    if not ai_data:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="AI Vision could not reliably decode document text.")

    return {
        "document_id": document_id,
        "document_type": doc_type,
        "filename": filename,
        "extracted_fields": ai_data,
        "extraction_method": "gemini_multimodal_vision",
    }


@router.post("/documents/{document_id}/approve")
async def approve_document_and_sync_profile(
    document_id: str,
    payload: DocumentApproveRequest,
    token_payload: dict = Depends(require_role("recruiter")),
):
    """
    POST /recruiter/documents/{document_id}/approve
    Approves the manual review document, saves confirmed fields, updates student profile,
    and logs immutable audit entry.
    """
    from app.document_detection.service import DocumentVerificationService

    doc = await verification_documents_collection.find_one({"document_id": document_id})
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found.")

    student_id = doc.get("student_id")
    user_id = doc.get("user_id") or student_id
    recruiter_id = token_payload.get("sub", "recruiter")
    now_iso = datetime.now(timezone.utc).isoformat()
    doc_type = doc.get("target_type") or doc.get("document_type") or "UG_MARKSHEET"

    student_doc = await students_collection.find_one({
        "$or": [{"student_id": student_id}, {"user_id": user_id}, {"email": student_id}]
    })

    await verification_documents_collection.update_one(
        {"document_id": document_id},
        {"$set": {
            "processing_status": "VERIFIED",
            "extracted_data": payload.extracted_fields,
            "verified_at": now_iso,
            "verified_by": recruiter_id,
            "reviewer_notes": payload.notes or "Approved by Recruiter via Human-in-the-Loop Review",
            "extraction_method": "gemini_vision_recruiter_assisted",
        }}
    )

    if student_doc:
        await DocumentVerificationService._sync_verified_profile(
            student_doc=student_doc,
            student_id=student_doc.get("student_id", student_id),
            user_id=student_doc.get("user_id", user_id),
            document_id=document_id,
            doc_type=doc_type,
            parsed_fields=payload.extracted_fields,
            clean_filename=doc.get("filename", "document.pdf"),
            file_url=doc.get("file_url", ""),
            grid_file_id=doc.get("grid_file_id", ""),
            confidences={"ocr": 99.0, "extraction": 99.0, "validation": 100.0},
            extraction_method="gemini_vision_recruiter_assisted",
        )

    await notify(
        user_ids=[user_id],
        type="document_status",
        title="Academic Document Verified",
        body=f"Your {doc_type.replace('_', ' ').title()} has been verified by the placement coordinator.",
        data={"document_id": document_id, "type": "document_status", "status": "VERIFIED"},
    )

    return {
        "message": "Document successfully approved and student profile synchronized.",
        "document_id": document_id,
        "status": "VERIFIED",
        "verified_by": recruiter_id,
    }


@router.post("/documents/{document_id}/reject")
async def reject_document(
    document_id: str,
    payload: DocumentRejectRequest,
    token_payload: dict = Depends(require_role("recruiter")),
):
    """
    POST /recruiter/documents/{document_id}/reject
    Rejects the document and notifies candidate with feedback.
    """
    doc = await verification_documents_collection.find_one({"document_id": document_id})
    if not doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Document not found.")

    recruiter_id = token_payload.get("sub", "recruiter")
    now_iso = datetime.now(timezone.utc).isoformat()
    user_id = doc.get("user_id") or doc.get("student_id")
    doc_type = doc.get("target_type") or doc.get("document_type") or "document"

    await verification_documents_collection.update_one(
        {"document_id": document_id},
        {"$set": {
            "processing_status": "REJECTED",
            "rejection_reason": payload.reason,
            "rejected_at": now_iso,
            "rejected_by": recruiter_id,
        }}
    )

    await notify(
        user_ids=[user_id],
        type="document_status",
        title=f"Document Verification Update: {doc_type.replace('_', ' ').title()}",
        body=f"Your uploaded document was rejected: {payload.reason}. Please re-upload a clear copy.",
        data={"document_id": document_id, "type": "document_status", "status": "REJECTED"},
    )

    return {
        "message": "Document rejected and candidate notified.",
        "document_id": document_id,
        "status": "REJECTED",
    }
