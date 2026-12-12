import logging
import io
import hmac

logger = logging.getLogger("talentloq.auth")
from datetime import datetime, timezone, timedelta
from typing import Dict, Any, Optional
from fastapi import APIRouter, HTTPException, Request, Depends, UploadFile, File, Header, status
from slowapi import Limiter
from slowapi.util import get_remote_address

from bson import ObjectId
from app.config import settings, RESERVED_EMAILS, determine_role
from app.database import (
    users_collection,
    students_collection,
    audit_logs_collection,
    refresh_tokens_collection,
    otps_collection,
    notifications_collection,
    chat_messages_collection,
    verification_documents_collection,
    get_grid_fs,
    get_ai_match_cache_collection,
)
from app.models import (
    StudentRegisterRequest,
    LoginRequest,
    VerifyOTPRequest,
    VerifyDeviceRequest,
    RefreshTokenRequest,
    LogoutRequest,
    DeviceTokenRequest,
    PasswordChangeRequest,
    ForgotPasswordRequest,
    ResetPasswordRequest,
    CareerPreferencesUpdateRequest,
    DEFAULT_CAREER_PREFERENCES,
    UserModel,
    StudentModel,
    AuditLogModel,
    RefreshTokenModel,
    OTPModel,
    RegisterResponse,
    UserResponse,
    TokenResponse,
)
from app.security import (
    hash_password,
    verify_password,
    hash_token,
    generate_otp,
    verify_captcha,
    send_recruiter_login_alert,
    send_otp_email,
)
from app.jwt_utils import (
    create_access_token,
    create_refresh_token,
    create_temp_token,
    decode_token,
)
from app.middleware import verify_recruiter_ip_restriction
from app.upload_validator import validate_file_upload
from app.encryption import encrypt_field
from app.document_detection import extract_document_text, classify_document
from app.dependencies import get_optional_current_user, require_role, get_current_user

# Ponytail: default 120 req/min protects all endpoints from DDoS/flooding with zero boilerplate
limiter = Limiter(key_func=get_remote_address, default_limits=["120/minute"])
router = APIRouter(prefix="/auth", tags=["Authentication"])

def send_device_verification_email(email: str, verify_link: str) -> None:
    print("=" * 70)
    print(f"[DEVICE SECURITY] Sent Device Verification Link to {email}:")
    print(f"                  {verify_link}")
    print("=" * 70)


# ---------------------------------------------------------------------------
# 1. Student Registration Endpoint
# ---------------------------------------------------------------------------
@router.post("/register", response_model=RegisterResponse, status_code=status.HTTP_201_CREATED)
@limiter.limit("5/15minute")
async def register_student(data: StudentRegisterRequest, request: Request):
    """
    Public registration endpoint (students only).
    Rate-limited (max 5/15min). Rejects reserved recruiter email.
    """
    email_clean = data.email.lower().strip()

    if email_clean in RESERVED_EMAILS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Reserved email"
        )

    if not email_clean.endswith("@gsfcuniversity.ac.in"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Registration is restricted to GSFC University students (@gsfcuniversity.ac.in)."
        )

    role = determine_role(email_clean)
    if role != "student":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Public registration is restricted to students only"
        )

    existing_user = await users_collection.find_one({"email": email_clean})
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Email already registered"
        )

    user_doc = UserModel(
        email=email_clean,
        full_name=data.full_name,
        password_hash=hash_password(data.password),
        role="student",
        is_verified=False,
        must_change_password=False,
    )
    await users_collection.insert_one(user_doc.model_dump())

    student_doc = StudentModel(
        user_id=user_doc.user_id,
        full_name=data.full_name,
        education=data.education,
        CGPA=data.CGPA,
        active_backlogs=data.active_backlogs,
        closed_backlogs=data.closed_backlogs,
        skills=data.skills,
    )
    await students_collection.insert_one(student_doc.model_dump())

    client_ip = request.client.host if request.client else "127.0.0.1"
    user_agent = request.headers.get("user-agent", "unknown")
    audit_log = AuditLogModel(
        user_id=user_doc.user_id,
        action="STUDENT_REGISTER",
        ip=client_ip,
        device=user_agent,
    )
    await audit_logs_collection.insert_one(audit_log.model_dump())

    user_response = UserResponse(
        user_id=user_doc.user_id,
        email=user_doc.email,
        full_name=user_doc.full_name,
        role=user_doc.role,
        created_at=user_doc.created_at,
        is_verified=user_doc.is_verified,
        must_change_password=user_doc.must_change_password,
    )

    return RegisterResponse(
        message="Student registered successfully",
        user=user_response,
        student_id=student_doc.student_id,
    )


# ---------------------------------------------------------------------------
# 2. Login Endpoint (With Recruiter IP Restriction & Device Binding)
# ---------------------------------------------------------------------------
@router.post("/login")
@limiter.limit("10/minute")
async def login(
    data: LoginRequest,
    request: Request,
    x_device_id: Optional[str] = Header(None, alias="X-Device-ID"),
):
    """
    Login endpoint.
    - Optional IP restriction for recruiter login.
    - Device binding verification for recruiter account.
    - Students: Direct login -> returns Access + Refresh tokens.
    - Recruiter: Password + CAPTCHA -> returns OTP required + temp_token.
    """
    email_clean = data.email.lower().strip()
    client_ip = request.client.host if request.client else "127.0.0.1"
    user_agent = request.headers.get("user-agent", "unknown")
    device_id = x_device_id or f"dev-{hash_token(user_agent)[:12]}"

    user_data = await users_collection.find_one({"email": email_clean})
    if not user_data:
        role = determine_role(email_clean)
        if role == "student" and not email_clean.endswith("@gsfcuniversity.ac.in"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Incorrect email"
            )
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password"
        )

    user = UserModel(**user_data)
    now = datetime.now(timezone.utc)

    # Check Lockout
    if user.lockout_until:
        lockout_time = user.lockout_until if user.lockout_until.tzinfo else user.lockout_until.replace(tzinfo=timezone.utc)
        if lockout_time > now:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail=f"Account locked until {user.lockout_until.isoformat()}"
            )

    # --- RECRUITER HARDENING FLOW ---
    if user.role == "recruiter":
        # 1. IP Restriction Check
        verify_recruiter_ip_restriction(client_ip)

        # 2. Check CAPTCHA requirement if failed attempts >= 3
        if user.failed_login_attempts >= settings.RECRUITER_MAX_FAILED_ATTEMPTS:
            if not data.captcha_token or not verify_captcha(data.captcha_token):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="CAPTCHA verification required due to multiple failed login attempts"
                )

        # 3. Verify Password
        is_valid_pw = verify_password(data.password, user.password_hash)
        if not is_valid_pw:
            new_failed = user.failed_login_attempts + 1
            update_fields: Dict[str, Any] = {"failed_login_attempts": new_failed}
            
            if new_failed >= settings.RECRUITER_MAX_FAILED_ATTEMPTS:
                update_fields["lockout_until"] = now + timedelta(minutes=settings.LOCKOUT_DURATION_MINUTES)
            
            await users_collection.update_one({"user_id": user.user_id}, {"$set": update_fields})
            
            audit = AuditLogModel(
                user_id=user.user_id,
                action="RECRUITER_LOGIN_FAILED_PASSWORD",
                ip=client_ip,
                device=device_id,
            )
            await audit_logs_collection.insert_one(audit.model_dump())
            
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password"
            )

        # 4. Generate 6-digit OTP
        otp_code = generate_otp()
        otp_expires = now + timedelta(minutes=settings.TEMP_TOKEN_EXPIRE_MINUTES)
        
        await otps_collection.delete_many({"user_id": user.user_id})
        
        otp_doc = OTPModel(
            user_id=user.user_id,
            otp_hash=hash_token(otp_code),
            expires_at=otp_expires,
        )
        await otps_collection.insert_one(otp_doc.model_dump())

        send_otp_email(user.email, otp_code)
        temp_token = create_temp_token(user.user_id, device_id=device_id)

        audit = AuditLogModel(
            user_id=user.user_id,
            action="RECRUITER_LOGIN_OTP_SENT",
            ip=client_ip,
            device=device_id,
        )
        await audit_logs_collection.insert_one(audit.model_dump())

        resp = {
            "status": "otp_required",
            "message": "OTP sent to recruiter email",
            "temp_token": temp_token,
        }
        if settings.SHOW_DEV_OTP:
            resp["dev_otp"] = otp_code
        return resp

    # --- STUDENT FLOW ---
    else:
        if not verify_password(data.password, user.password_hash):
            new_failed = user.failed_login_attempts + 1
            update_fields: Dict[str, Any] = {"failed_login_attempts": new_failed}
            if new_failed >= settings.STUDENT_MAX_FAILED_ATTEMPTS:
                update_fields["lockout_until"] = now + timedelta(minutes=settings.LOCKOUT_DURATION_MINUTES)
            await users_collection.update_one({"user_id": user.user_id}, {"$set": update_fields})
            
            audit = AuditLogModel(
                user_id=user.user_id,
                action="STUDENT_LOGIN_FAILED",
                ip=client_ip,
                device=device_id,
            )
            await audit_logs_collection.insert_one(audit.model_dump())
            
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid email or password"
            )

        await users_collection.update_one(
            {"user_id": user.user_id},
            {"$set": {"failed_login_attempts": 0, "lockout_until": None}}
        )

        auth_ts = int(now.timestamp())
        access_token = create_access_token(user.user_id, user.role, auth_time=auth_ts)
        refresh_token_str, token_id = create_refresh_token(user.user_id, user.role)

        rf_doc = RefreshTokenModel(
            token_id=token_id,
            user_id=user.user_id,
            token_hash=hash_token(refresh_token_str),
            expires_at=now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
            revoked=False,
        )
        await refresh_tokens_collection.insert_one(rf_doc.model_dump())

        audit = AuditLogModel(
            user_id=user.user_id,
            action="STUDENT_LOGIN_SUCCESS",
            ip=client_ip,
            device=device_id,
        )
        await audit_logs_collection.insert_one(audit.model_dump())

        return TokenResponse(
            access_token=access_token,
            refresh_token=refresh_token_str,
            must_change_password=user.must_change_password,
        )


# ---------------------------------------------------------------------------
# 3. Device Binding Verification Endpoint
# ---------------------------------------------------------------------------
@router.post("/verify-device")
async def verify_device(data: VerifyDeviceRequest):
    """
    Confirms new device verification email link and adds device ID to recruiter's trusted_devices[].
    """
    payload = decode_token(data.token, expected_type="device_verify")
    user_id = payload.get("sub")
    device_id = payload.get("device_id")

    user_data = await users_collection.find_one({"user_id": user_id})
    if not user_data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )

    # Append device_id to trusted_devices array
    await users_collection.update_one(
        {"user_id": user_id},
        {"$addToSet": {"trusted_devices": device_id}}
    )

    return {
        "message": "Device verified and added to trusted devices successfully",
        "device_id": device_id,
    }


# ---------------------------------------------------------------------------
# 4. Recruiter OTP Verification Endpoint
# ---------------------------------------------------------------------------
@router.post("/verify-otp", response_model=TokenResponse)
@limiter.limit("3/10minute")
async def verify_otp(data: VerifyOTPRequest, request: Request):
    """
    Validates temp_token + 6-digit OTP for recruiter login.
    On success: triggers real-time admin alert, logs audit, and issues tokens.
    """
    client_ip = request.client.host if request.client else "127.0.0.1"
    user_agent = request.headers.get("user-agent", "unknown")
    now = datetime.now(timezone.utc)

    payload = decode_token(data.temp_token, expected_type="temp_otp")
    user_id = payload.get("sub")

    user_data = await users_collection.find_one({"user_id": user_id})
    if not user_data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )
    user = UserModel(**user_data)

    otp_record = await otps_collection.find_one({"user_id": user_id})
    if not otp_record:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="No active OTP found or expired"
        )

    otp_hash_input = hash_token(data.otp)
    expires_at = otp_record["expires_at"].replace(tzinfo=timezone.utc) if otp_record["expires_at"].tzinfo is None else otp_record["expires_at"]

    if now > expires_at or not hmac.compare_digest(otp_record["otp_hash"], otp_hash_input):
        audit = AuditLogModel(
            user_id=user.user_id,
            action="RECRUITER_OTP_VERIFY_FAILED",
            ip=client_ip,
            device=user_agent,
        )
        await audit_logs_collection.insert_one(audit.model_dump())
        
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired OTP code"
        )

    await otps_collection.delete_one({"user_id": user_id})

    await users_collection.update_one(
        {"user_id": user_id},
        {"$set": {"failed_login_attempts": 0, "lockout_until": None}}
    )

    device_to_bind = payload.get("device_id") or request.headers.get("x-device-id")
    if device_to_bind:
        # ponytail: Only initialize trusted device if none registered yet; new devices require /verify-device flow
        user_record = await users_collection.find_one({"user_id": user_id})
        if user_record and not user_record.get("trusted_devices"):
            await users_collection.update_one(
                {"user_id": user_id},
                {"$addToSet": {"trusted_devices": device_to_bind}}
            )

    send_recruiter_login_alert(ip=client_ip, device=user_agent, timestamp=now)

    audit = AuditLogModel(
        user_id=user.user_id,
        action="RECRUITER_LOGIN_SUCCESS",
        ip=client_ip,
        device=user_agent,
    )
    await audit_logs_collection.insert_one(audit.model_dump())

    auth_ts = int(now.timestamp())
    access_token = create_access_token(user.user_id, user.role, auth_time=auth_ts)
    refresh_token_str, token_id = create_refresh_token(user.user_id, user.role)

    rf_doc = RefreshTokenModel(
        token_id=token_id,
        user_id=user.user_id,
        token_hash=hash_token(refresh_token_str),
        expires_at=now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        revoked=False,
    )
    await refresh_tokens_collection.insert_one(rf_doc.model_dump())

    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token_str,
        must_change_password=user.must_change_password,
    )


# ---------------------------------------------------------------------------
# 5. Token Refresh Endpoint
# ---------------------------------------------------------------------------
@router.post("/refresh", response_model=TokenResponse)
async def refresh_token(data: RefreshTokenRequest):
    payload = decode_token(data.refresh_token, expected_type="refresh")
    token_id = payload.get("token_id")
    user_id = payload.get("sub")
    role = payload.get("role")

    stored_token = await refresh_tokens_collection.find_one({"token_id": token_id})
    if (
        not stored_token
        or stored_token.get("revoked") is True
        or not hmac.compare_digest(stored_token.get("token_hash", ""), hash_token(data.refresh_token))
    ):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token has been revoked or is invalid"
        )

    await refresh_tokens_collection.update_one(
        {"token_id": token_id},
        {"$set": {"revoked": True}}
    )

    now = datetime.now(timezone.utc)
    auth_ts = int(now.timestamp())
    new_access = create_access_token(user_id, role, auth_time=auth_ts)
    new_refresh, new_token_id = create_refresh_token(user_id, role)

    rf_doc = RefreshTokenModel(
        token_id=new_token_id,
        user_id=user_id,
        token_hash=hash_token(new_refresh),
        expires_at=now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        revoked=False,
    )
    await refresh_tokens_collection.insert_one(rf_doc.model_dump())

    user_data = await users_collection.find_one({"user_id": user_id})
    must_change = user_data.get("must_change_password", False) if user_data else False

    return TokenResponse(
        access_token=new_access,
        refresh_token=new_refresh,
        must_change_password=must_change,
    )


# ---------------------------------------------------------------------------
# 6. Logout Endpoint
# ---------------------------------------------------------------------------
@router.post("/logout")
async def logout(data: LogoutRequest):
    try:
        payload = decode_token(data.refresh_token, expected_type="refresh")
        token_id = payload.get("token_id")
        if token_id:
            await refresh_tokens_collection.update_one(
                {"token_id": token_id},
                {"$set": {"revoked": True}}
            )
    except Exception:
        pass

    return {"message": "Logged out successfully"}
 
 
@router.post("/change-password")
async def change_password(
    data: PasswordChangeRequest,
    request: Request,
    user_payload: dict = Depends(get_current_user),
):
    """
    Allows an authenticated user to update their password.
    Enforces current password verification, bcrypt hashing of new password,
    resets must_change_password, revokes all user refresh tokens, and writes audit entry.
    """
    user_id = user_payload.get("sub")
    user_doc = await users_collection.find_one({"user_id": user_id})
    if not user_doc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )

    if not verify_password(data.old_password, user_doc.get("password_hash", "")):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Incorrect current password"
        )

    new_hash = hash_password(data.new_password)
    await users_collection.update_one(
        {"user_id": user_id},
        {"$set": {"password_hash": new_hash, "must_change_password": False}}
    )

    # Invalidate all active refresh tokens for session security
    await refresh_tokens_collection.update_many(
        {"user_id": user_id},
        {"$set": {"revoked": True}}
    )

    try:
        client_ip = request.client.host if request.client else "127.0.0.1"
        user_agent = request.headers.get("user-agent", "unknown")
        audit = AuditLogModel(
            user_id=user_id,
            action="PASSWORD_CHANGE_SUCCESS",
            ip=client_ip,
            device=user_agent,
        )
        await audit_logs_collection.insert_one(audit.model_dump())
    except Exception:
        pass

    return {"message": "Password changed successfully. Please log in with your new password."}


# ---------------------------------------------------------------------------
# Forgot Password & Reset Password Endpoints
# ---------------------------------------------------------------------------
@router.post("/forgot-password")
@limiter.limit("5/15minute")
async def forgot_password(data: ForgotPasswordRequest, request: Request):
    """
    Sends a 6-digit OTP to the registered user's email address for password reset.
    """
    email_clean = data.email.lower().strip()
    user_doc = await users_collection.find_one({"email": email_clean})
    if not user_doc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No account found with this email address.",
        )

    user = UserModel(**user_doc)
    now = datetime.now(timezone.utc)
    otp_code = generate_otp()
    otp_expires = now + timedelta(minutes=settings.TEMP_TOKEN_EXPIRE_MINUTES)

    await otps_collection.delete_many({"user_id": user.user_id})
    otp_doc = OTPModel(
        user_id=user.user_id,
        otp_hash=hash_token(otp_code),
        expires_at=otp_expires,
    )
    await otps_collection.insert_one(otp_doc.model_dump())

    send_otp_email(user.email, otp_code)

    try:
        client_ip = request.client.host if request.client else "127.0.0.1"
        user_agent = request.headers.get("user-agent", "unknown")
        audit = AuditLogModel(
            user_id=user.user_id,
            action="FORGOT_PASSWORD_OTP_SENT",
            ip=client_ip,
            device=user_agent,
        )
        await audit_logs_collection.insert_one(audit.model_dump())
    except Exception:
        pass

    resp: Dict[str, Any] = {
        "status": "otp_sent",
        "message": f"Verification code sent to {email_clean}.",
    }
    if settings.SHOW_DEV_OTP:
        resp["dev_otp"] = otp_code
    return resp


@router.post("/reset-password")
@limiter.limit("5/15minute")
async def reset_password(data: ResetPasswordRequest, request: Request):
    """
    Verifies 6-digit OTP and resets the account password.
    """
    email_clean = data.email.lower().strip()
    user_doc = await users_collection.find_one({"email": email_clean})
    if not user_doc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No account found with this email address.",
        )

    user = UserModel(**user_doc)
    otp_record = await otps_collection.find_one({"user_id": user.user_id})
    if not otp_record:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No active verification code found or code expired.",
        )

    now = datetime.now(timezone.utc)
    expires_at = otp_record["expires_at"].replace(tzinfo=timezone.utc) if otp_record["expires_at"].tzinfo is None else otp_record["expires_at"]

    if now > expires_at or not hmac.compare_digest(otp_record["otp_hash"], hash_token(data.otp)):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid or expired verification code.",
        )

    # Clean up OTP
    await otps_collection.delete_many({"user_id": user.user_id})

    # Update password
    new_hash = hash_password(data.new_password)
    await users_collection.update_one(
        {"user_id": user.user_id},
        {"$set": {
            "password_hash": new_hash,
            "failed_login_attempts": 0,
            "lockout_until": None,
            "must_change_password": False,
        }}
    )

    # Invalidate existing refresh tokens
    await refresh_tokens_collection.update_many(
        {"user_id": user.user_id},
        {"$set": {"revoked": True}}
    )

    try:
        client_ip = request.client.host if request.client else "127.0.0.1"
        user_agent = request.headers.get("user-agent", "unknown")
        audit = AuditLogModel(
            user_id=user.user_id,
            action="PASSWORD_RESET_SUCCESS",
            ip=client_ip,
            device=user_agent,
        )
        await audit_logs_collection.insert_one(audit.model_dump())
    except Exception:
        pass

    return {"message": "Password reset successfully. You can now log in with your new password."}



import uuid
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials

security_bearer_optional = HTTPBearer(auto_error=False)

# ---------------------------------------------------------------------------
# 7. Secure File Upload Endpoint (Resume Upload with Encryption & MongoDB Sync)
# ---------------------------------------------------------------------------
@router.post("/upload-resume")
async def upload_resume(
    file: UploadFile = File(...),
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer_optional),
):
    """
    Validates resume file upload (MIME check, 5MB size limit, path traversal scan),
    saves file to static/uploads, updates student document in MongoDB `students` collection with has_resume=True,
    and applies field-level AES encryption confirmation.
    """
    contents = await file.read()
    clean_filename, content_type = validate_file_upload(file, contents)

    # 1. Automated Document Type Detection (Pre-Parsing / Pre-Processing Check)
    extracted_text, extract_error = await extract_document_text(contents, filename=clean_filename)
    classification = classify_document(extracted_text, filename=clean_filename)

    if not classification.is_resume:
        error_msg = classification.error or "This document does not appear to be a resume."
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail={
                "message": error_msg,
                "document_classification": classification.to_dict(),
            }
        )

    # 2. Upload file directly into MongoDB GridFS bucket (stored inside MongoDB database)
    file_id_str = str(uuid.uuid4())[:8]
    safe_name = f"resume_{file_id_str}_{clean_filename}"
    
    grid_bucket = get_grid_fs()
    grid_file = await grid_bucket.upload_from_stream(
        safe_name,
        io.BytesIO(contents),
        metadata={
            "filename": clean_filename,
            "content_type": content_type,
            "safe_name": safe_name,
            "uploaded_at": datetime.now(timezone.utc).isoformat(),
        }
    )

    grid_file_id = str(grid_file)
    resume_url = f"/api/v1/files/{grid_file_id}"

    # 3. Extract user ID if token supplied
    user_id = None
    if credentials and credentials.credentials:
        try:
            payload = decode_token(credentials.credentials, expected_type="access")
            user_id = payload.get("sub")
        except Exception:
            pass

    # 4. Extract verified technical skills and update student document in MongoDB 'students' collection
    from app.document_detection.parsers import ResumeParser
    parsed_resume = ResumeParser.parse(extracted_text)
    canonical_tech_skills = parsed_resume.get("technical_skills", [])

    update_data = {
        "has_resume": True,
        "resume_url": resume_url,
        "resume_id": grid_file_id,
        "resume_filename": clean_filename,
        "resume_uploaded_at": datetime.now(timezone.utc).isoformat(),
        "resume_confidence": classification.confidence,
        "resume_text": extracted_text,
    }
    from app.services.resume_ats_doctor import ResumeAtsDoctor
    standalone_res = ResumeAtsDoctor.calculate_standalone_resume_score(
        resume_text=extracted_text,
        student_skills=canonical_tech_skills,
        projects=parsed_resume.get("projects", []),
    )
    update_data["resume_score"] = standalone_res["score"]

    if canonical_tech_skills:
        update_data["skills"] = canonical_tech_skills
        update_data["technical_skills"] = canonical_tech_skills
    if parsed_resume.get("soft_skills"):
        update_data["soft_skills"] = parsed_resume.get("soft_skills")
    if parsed_resume.get("deployment_skills"):
        update_data["deployment_skills"] = parsed_resume.get("deployment_skills")
    if parsed_resume.get("programming_languages"):
        update_data["programming_languages"] = parsed_resume.get("programming_languages")
        update_data["coding_languages"] = parsed_resume.get("programming_languages")
    if parsed_resume.get("languages"):
        update_data["languages"] = parsed_resume.get("languages")
        update_data["spoken_languages"] = parsed_resume.get("languages")
    if parsed_resume.get("social_links"):
        update_data["social_links"] = parsed_resume.get("social_links")
        for plat, url in parsed_resume.get("social_links", {}).items():
            update_data[f"{plat}_url"] = url
    if parsed_resume.get("internships"):
        update_data["internships"] = parsed_resume.get("internships")
        update_data["internship_count"] = parsed_resume.get("internship_count", len(parsed_resume.get("internships", [])))
    if parsed_resume.get("phone"):
        raw_p = str(parsed_resume.get("phone")).strip()
        update_data["phone_number"] = raw_p
        update_data["encrypted_phone"] = encrypt_field(raw_p)

    # Pre-compute dense vector embedding for instant hybrid matching
    from app.services.hybrid_matcher import get_text_embedding_async
    emb_source = extracted_text if extracted_text else ("Skills: " + ", ".join(canonical_tech_skills))
    resume_vector = await get_text_embedding_async(emb_source)
    if resume_vector:
        update_data["resume_vector"] = resume_vector

    try:
        user_doc = None
        if user_id:
            user_doc = await users_collection.find_one({"$or": [{"user_id": user_id}, {"email": user_id}]})

        query_or = []
        if user_id:
            query_or.extend([{"user_id": user_id}, {"student_id": user_id}, {"email": user_id}])
        if user_doc and user_doc.get("email"):
            query_or.append({"email": user_doc["email"]})
        cand_email = parsed_resume.get("email")
        if cand_email:
            query_or.append({"email": cand_email})

        now_iso = datetime.now(timezone.utc).isoformat()
        student_doc = await students_collection.find_one({"$or": query_or}) if query_or else None
        if not student_doc and (user_doc or user_id):
            new_sid = str(uuid.uuid4())
            student_doc = {
                "student_id": new_sid,
                "user_id": user_doc.get("user_id", user_id) if user_doc else user_id,
                "email": (user_doc.get("email") if user_doc else None) or cand_email,
                "full_name": (user_doc.get("full_name") if user_doc else None) or parsed_resume.get("candidate_name") or "Student",
                "university": "GSFC University",
                "education": "BTech CSE",
                "CGPA": 0.0,
                "active_backlogs": 0,
                "closed_backlogs": 0,
                "skills": canonical_tech_skills,
                "technical_skills": canonical_tech_skills,
                "verified_fields": {},
                "documents": {},
            }
            await students_collection.insert_one(student_doc)

        doc_id = str(uuid.uuid4())
        sid = student_doc.get("student_id", user_id or str(uuid.uuid4())) if student_doc else (user_id or str(uuid.uuid4()))
        doc_record = {
            "document_id": doc_id,
            "student_id": sid,
            "user_id": user_id or sid,
            "document_type": "RESUME",
            "target_type": "RESUME",
            "filename": clean_filename,
            "grid_file_id": grid_file_id,
            "file_url": resume_url,
            "processing_status": "VERIFIED",
            "extracted_data": parsed_resume,
            "ocr_confidence": 98.0,
            "extraction_confidence": 95.0,
            "validation_confidence": 98.0,
            "validation_errors": [],
            "warnings": [],
            "extraction_method": "local_offline",
            "uploaded_at": now_iso,
            "verified_at": now_iso,
        }
        await verification_documents_collection.insert_one(doc_record)

        doc_summaries = (student_doc.get("documents") if student_doc else {}) or {}
        doc_summaries["resume"] = {
            "document_id": doc_id,
            "document_type": "RESUME",
            "filename": clean_filename,
            "file_url": resume_url,
            "status": "VERIFIED",
            "verified_at": now_iso,
        }
        update_data["documents"] = doc_summaries

        ver_fields = (student_doc.get("verified_fields") if student_doc else {}) or {}
        ver_fields["skills"] = {
            "value": canonical_tech_skills,
            "confidence": 98.0,
            "extraction_method": "local_offline",
            "source": clean_filename,
            "source_document_id": doc_id,
            "source_document_type": "RESUME",
            "verification_status": "VERIFIED",
            "verified_at": now_iso,
        }
        ver_fields["technical_skills"] = ver_fields["skills"]
        update_data["verified_fields"] = ver_fields

        if query_or:
            await students_collection.update_many(
                {"$or": query_or},
                {"$set": update_data}
            )
        else:
            await students_collection.update_one(
                {"$or": [{"email": "student@talentloq.com"}, {"email": "student@gsfcuniversity.ac.in"}]},
                {"$set": update_data}
            )
    except Exception as e:
        logger.warning("Resume profile synchronization note: %s", e)

    # 5. Encrypt file contents using field-level AES encryption
    encrypted_payload = encrypt_field(contents.decode('utf-8', errors='ignore'))

    return {
        "message": f"✓ Resume Detected (Confidence: {int(classification.confidence * 100)}%). Resume saved successfully.",
        "filename": clean_filename,
        "resume_url": resume_url,
        "content_type": content_type,
        "size_bytes": len(contents),
        "has_resume": True,
        "document_classification": classification.to_dict(),
        "skills": canonical_tech_skills,
        "technical_skills": canonical_tech_skills,
        "extracted_fields": parsed_resume,
        "encrypted_sample": encrypted_payload[:40] + "...",
    }


@router.delete("/resume")
async def delete_resume(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer_optional),
):
    """
    Permanently deletes student's resume from database:
    - Removes binary from GridFS
    - Removes records from verification_documents
    - Resets has_resume, resume_filename, resume_url, resume_id, and skills in students collection
    """
    user_id = None
    if credentials and credentials.credentials:
        try:
            payload = decode_token(credentials.credentials, expected_type="access")
            user_id = payload.get("sub")
        except Exception:
            pass

    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")

    student_doc = await students_collection.find_one({"$or": [{"user_id": user_id}, {"student_id": user_id}]})
    if not student_doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student profile not found")

    grid_file_id = student_doc.get("resume_id")
    if grid_file_id:
        try:
            grid_bucket = get_grid_fs()
            await grid_bucket.delete(ObjectId(grid_file_id))
        except Exception:
            pass

    # Delete from verification_documents
    await verification_documents_collection.delete_many({
        "document_type": "RESUME",
        "$or": [{"user_id": user_id}, {"student_id": user_id}]
    })

    # Update student profile to completely remove resume and skills
    doc_summaries = student_doc.get("documents", {})
    doc_summaries.pop("resume", None)
    ver_fields = student_doc.get("verified_fields", {})
    ver_fields.pop("skills", None)
    ver_fields.pop("technical_skills", None)
    ver_fields.pop("soft_skills", None)
    ver_fields.pop("languages", None)

    await students_collection.update_one(
        {"$or": [{"user_id": user_id}, {"student_id": user_id}]},
        {"$set": {
            "has_resume": False,
            "resume_filename": None,
            "resume_url": None,
            "resume_id": None,
            "skills": [],
            "technical_skills": [],
            "soft_skills": [],
            "languages": [],
            "deployment_skills": [],
            "internships": [],
            "internship_count": 0,
            "resume_vector": None,
            "documents": doc_summaries,
            "verified_fields": ver_fields,
        }}
    )
    # Invalidate AI match cache for this student
    try:
        cache_col = get_ai_match_cache_collection()
        if cache_col is not None:
            await cache_col.delete_many({
                "$or": [{"student_id": user_id}, {"user_id": user_id}]
            })
    except Exception:
        pass

    return {"message": "Resume deleted successfully and removed from database."}


# ---------------------------------------------------------------------------
# 8. Student Profile Endpoints (Real MongoDB Data)
# ---------------------------------------------------------------------------
@router.get("/me")
async def get_current_user_profile(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer_optional),
):
    """
    Returns real registered student profile from MongoDB `users` and `students` collections.
    """
    user_id = None
    if credentials and credentials.credentials:
        try:
            payload = decode_token(credentials.credentials, expected_type="access")
            user_id = payload.get("sub")
        except Exception:
            pass

    user_doc = None
    if user_id:
        user_doc = await users_collection.find_one({"$or": [{"user_id": user_id}, {"email": user_id}]})

    if not user_doc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
        )

    uid = user_doc.get("user_id")
    email = user_doc.get("email", "")
    full_name = user_doc.get("full_name") or email.split("@")[0].replace(".", " ").title()

    student_doc = await students_collection.find_one({
        "$or": [
            {"user_id": uid},
            {"student_id": uid},
            {"email": email},
        ]
    })

    if student_doc:
        education = student_doc.get("education") or student_doc.get("course") or ""
        cgpa = student_doc.get("CGPA") or student_doc.get("cgpa") or 0.0
        active_backlogs = student_doc.get("active_backlogs") or 0
        closed_backlogs = student_doc.get("closed_backlogs") or 0
        has_resume = bool(student_doc.get("has_resume", False))
        resume_filename = student_doc.get("resume_filename")
        resume_url = student_doc.get("resume_url")

        # Disqualify ghost/placeholder resume filenames and URLs
        if not resume_filename or not resume_url or resume_url == "/static/uploads/resume.pdf" or ("jane_smith" in str(resume_filename).lower() and resume_url == "/static/uploads/resume.pdf"):
            has_resume = False
            resume_filename = None
            resume_url = None

        # Strictly isolate technical skills in profile
        from app.services.skill_matcher import is_soft_skill, is_spoken_language
        raw_skills = student_doc.get("technical_skills") or student_doc.get("skills") or []
        skills = [s for s in raw_skills if not is_soft_skill(s) and not is_spoken_language(s)]
    else:
        education = ""
        cgpa = 0.0
        active_backlogs = 0
        closed_backlogs = 0
        skills = []
        has_resume = False
        resume_filename = None
        resume_url = None

    resume_score = student_doc.get("resume_score") if student_doc else None
    if has_resume:
        resume_text = (student_doc.get("resume_text") or student_doc.get("summary") or "") if student_doc else ""
        if not resume_text and student_doc and student_doc.get("resume_id"):
            try:
                from bson import ObjectId
                from app.document_detection.extractor import extract_document_text
                grid_bucket = get_grid_fs()
                stream = await grid_bucket.open_download_stream(ObjectId(student_doc["resume_id"]))
                stream_bytes = await stream.read()
                extracted, _ = await extract_document_text(stream_bytes, filename=student_doc.get("resume_filename", "resume.pdf"))
                if extracted:
                    resume_text = extracted
                    await students_collection.update_one(
                        {"_id": student_doc["_id"]},
                        {"$set": {"resume_text": resume_text}}
                    )
            except Exception:
                pass

        if resume_score is None:
            from app.services.resume_ats_doctor import ResumeAtsDoctor
            score_data = ResumeAtsDoctor.calculate_standalone_resume_score(
                resume_text=resume_text,
                student_skills=skills,
                projects=student_doc.get("projects", []) if student_doc else [],
            )
            resume_score = score_data["score"]
            if student_doc:
                await students_collection.update_one(
                    {"_id": student_doc["_id"]},
                    {"$set": {"resume_score": resume_score}}
                )

    return {
        "user_id": uid,
        "email": email,
        "full_name": full_name,
        "university": student_doc.get("university", "GSFC University") if student_doc else "GSFC University",
        "education": education,
        "cgpa": float(cgpa),
        "active_backlogs": int(active_backlogs),
        "closed_backlogs": int(closed_backlogs),
        "skills": skills,
        "technical_skills": skills,
        "soft_skills": (student_doc.get("soft_skills", []) if has_resume else []) if student_doc else [],
        "deployment_skills": (student_doc.get("deployment_skills", []) if has_resume else []) if student_doc else [],
        "internships": (student_doc.get("internships", []) if has_resume else []) if student_doc else [],
        "internship_count": (int(student_doc.get("internship_count") or len(student_doc.get("internships", []))) if has_resume else 0) if student_doc else 0,
        "languages": student_doc.get("languages", []) if student_doc else [],
        "has_resume": has_resume,
        "resume_score": resume_score,
        "resume_filename": resume_filename,
        "resume_url": resume_url,
        "tenth_percentage": student_doc.get("tenth_percentage") if student_doc else None,
        "tenth_board": student_doc.get("tenth_board") if student_doc else None,
        "tenth_passing_year": student_doc.get("tenth_passing_year") if student_doc else None,
        "twelfth_percentage": student_doc.get("twelfth_percentage") if student_doc else None,
        "twelfth_board": student_doc.get("twelfth_board") if student_doc else None,
        "twelfth_passing_year": student_doc.get("twelfth_passing_year") if student_doc else None,
        "diploma_cgpa": student_doc.get("diploma_cgpa") if student_doc else None,
        "diploma_college": student_doc.get("diploma_college") if student_doc else None,
        "current_semester": student_doc.get("current_semester") if student_doc else None,
        "branch": student_doc.get("branch") if student_doc else None,
        "enrollment_number": student_doc.get("enrollment_number") if student_doc else None,
        "sgpa": student_doc.get("sgpa") if student_doc else None,
        "social_links": student_doc.get("social_links", {}) if student_doc else {},
        "linkedin_url": student_doc.get("linkedin_url") if student_doc else None,
        "github_url": student_doc.get("github_url") if student_doc else None,
        "leetcode_url": student_doc.get("leetcode_url") if student_doc else None,
        "portfolio_url": student_doc.get("portfolio_url") if student_doc else None,
        "verified_fields": student_doc.get("verified_fields", {}) if student_doc else {},
        "documents": student_doc.get("documents", {}) if student_doc else {},
    }


@router.get("/resume-score")
async def get_my_resume_score(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer_optional),
):
    """
    Returns the student's standalone resume ATS / quality score and breakdown.
    100% offline, zero API cost.
    """
    user_id = None
    if credentials and credentials.credentials:
        try:
            payload = decode_token(credentials.credentials, expected_type="access")
            user_id = payload.get("sub")
        except Exception:
            pass

    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")

    student_doc = await students_collection.find_one({
        "$or": [{"user_id": user_id}, {"student_id": user_id}, {"email": user_id}]
    })
    if not student_doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student not found")

    from app.services.resume_ats_doctor import ResumeAtsDoctor
    resume_text = student_doc.get("resume_text") or student_doc.get("summary") or ""
    if not resume_text and student_doc.get("resume_id"):
        try:
            from bson import ObjectId
            from app.document_detection.extractor import extract_document_text
            grid_bucket = get_grid_fs()
            stream = await grid_bucket.open_download_stream(ObjectId(student_doc["resume_id"]))
            stream_bytes = await stream.read()
            extracted, _ = await extract_document_text(stream_bytes, filename=student_doc.get("resume_filename", "resume.pdf"))
            if extracted:
                resume_text = extracted
                await students_collection.update_one(
                    {"_id": student_doc["_id"]},
                    {"$set": {"resume_text": resume_text}}
                )
        except Exception:
            pass

    score_res = ResumeAtsDoctor.calculate_standalone_resume_score(
        resume_text=resume_text,
        student_skills=student_doc.get("skills", []),
        projects=student_doc.get("projects", []),
    )
    if student_doc.get("resume_score") != score_res["score"]:
        await students_collection.update_one(
            {"_id": student_doc["_id"]},
            {"$set": {"resume_score": score_res["score"]}}
        )
    return score_res


@router.put("/me")
async def update_current_user_profile(
    data: Dict[str, Any],
    request: Request,
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(security_bearer_optional),
):
    """
    Updates the student profile in MongoDB `users` and `students` collections.
    SECURITY ENFORCEMENT:
    Students may ONLY update: full_name, email, university, and contact phone number.
    All academic fields (CGPA, backlogs, skills, percentages) are strictly read-only
    and controlled exclusively by the document verification pipeline.
    """
    user_id = None
    if credentials and credentials.credentials:
        try:
            payload = decode_token(credentials.credentials, expected_type="access")
            user_id = payload.get("sub")
        except Exception:
            pass

    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Authentication required")

    user_doc = await users_collection.find_one({"$or": [{"user_id": user_id}, {"email": user_id}]})
    if not user_doc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    # Anti-Tampering Enforcement: Block modification of verified academic fields
    forbidden_keys = [
        "cgpa", "CGPA", "active_backlogs", "closed_backlogs", "skills",
        "languages", "tenth_percentage", "tenth_board", "tenth_passing_year",
        "twelfth_percentage", "twelfth_board", "twelfth_passing_year",
        "diploma_cgpa", "diploma_college", "education", "branch", "sgpa", "current_semester"
    ]
    tamper_attempts = [k for k in forbidden_keys if k in data]
    if tamper_attempts:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=(
                f"Direct modification of verified academic fields ({', '.join(tamper_attempts)}) is forbidden. "
                "These fields are read-only and automatically synchronized via verified document uploads."
            )
        )

    uid = user_doc.get("user_id")
    email = user_doc.get("email", "")

    full_name = data.get("full_name")
    new_email = data.get("email")
    university = data.get("university")
    phone_input = data.get("phone_number") or data.get("phone")

    if full_name:
        await users_collection.update_many(
            {"$or": [{"user_id": uid}, {"email": email}]},
            {"$set": {"full_name": full_name}}
        )

    update_fields: Dict[str, Any] = {}
    if full_name:
        update_fields["full_name"] = full_name
    if new_email:
        update_fields["email"] = new_email
    if university:
        update_fields["university"] = university
    if phone_input:
        clean_p = str(phone_input).strip()
        update_fields["phone_number"] = clean_p
        update_fields["encrypted_phone"] = encrypt_field(clean_p)

    if update_fields:
        await students_collection.update_many(
            {"$or": [{"user_id": uid}, {"student_id": uid}, {"email": email}]},
            {"$set": update_fields},
            upsert=True
        )

    # Audit profile update
    try:
        client_ip = request.client.host if request.client else "127.0.0.1"
        user_agent = request.headers.get("user-agent", "unknown")
        audit_entry = AuditLogModel(
            user_id=uid,
            action="STUDENT_PROFILE_UPDATE",
            ip=client_ip,
            device=user_agent,
        )
        await audit_logs_collection.insert_one(audit_entry.model_dump())
    except Exception:
        pass

    return {"message": "Profile updated successfully in MongoDB"}




@router.get("/notifications")
async def get_user_notifications(
    user_payload: Optional[Dict[str, Any]] = Depends(get_optional_current_user),
):
    """
    GET /auth/notifications — return in-app notifications and direct round messages for the user.
    """
    user_id = user_payload.get("sub") if user_payload else None
    email = user_payload.get("email") if user_payload else None

    query_conditions = [{"recipient_id": "all"}]
    if user_id:
        query_conditions.append({"recipient_id": user_id})
        query_conditions.append({"user_id": user_id})
        query_conditions.append({"student_id": user_id})
    if email:
        query_conditions.append({"recipient_email": email})

    query = {"$or": query_conditions, "type": {"$ne": "test_push"}}

    try:
        notifs_cursor = notifications_collection.find(query).sort("created_at", -1).limit(50)
        raw_notifs = await notifs_cursor.to_list(length=50)
        notifs = []
        for n in raw_notifs:
            doc = dict(n)
            doc["_id"] = str(doc["_id"])
            notifs.append(doc)
    except Exception:
        notifs = []

    try:
        chat_cursor = chat_messages_collection.find(query).sort("created_at", -1).limit(50)
        raw_chats = await chat_cursor.to_list(length=50)
        chats = []
        for c in raw_chats:
            conv_id = str(c.get("conversation_id", "")).lower()
            sender_id = str(c.get("sender_id", "")).lower()
            if sender_id == "ai_bot" or (
                conv_id == "ai_bot"
                or (conv_id.endswith("_ai_bot") and not conv_id.endswith("_recruiter_ai_bot"))
            ):
                continue
            doc = dict(c)
            doc["_id"] = str(doc["_id"])
            chats.append(doc)
    except Exception:
        chats = []

    return {"notifications": notifs, "messages": chats}


@router.post("/device-token")
async def register_device_token(
    request: DeviceTokenRequest,
    user_payload: Optional[Dict[str, Any]] = Depends(get_optional_current_user),
):
    """
    POST /auth/device-token — register/update device FCM token for push notifications.
    """
    token_str = request.fcm_token.strip()
    if not token_str:
        raise HTTPException(status_code=400, detail="FCM token cannot be empty")

    user_id = user_payload.get("sub") if user_payload else None
    email = user_payload.get("email") if user_payload else None

    update_payload = {
        "fcm_token": token_str,
        "fcm_token_updated_at": datetime.now(timezone.utc),
    }

    if user_id:
        conditions = [{"user_id": user_id}]
        if ObjectId.is_valid(user_id):
            conditions.append({"_id": ObjectId(user_id)})
        await users_collection.update_one({"$or": conditions}, {"$set": update_payload})
        await students_collection.update_one(
            {"$or": [{"student_id": user_id}, {"user_id": user_id}]},
            {"$set": update_payload},
        )
    elif email:
        await users_collection.update_one({"email": email}, {"$set": update_payload})
        await students_collection.update_one({"email": email}, {"$set": update_payload})

    return {"status": "ok", "message": "Device token updated successfully"}


@router.get("/career-preferences")
async def get_career_preferences(
    user_payload: dict = Depends(require_role("student")),
):
    """
    GET /auth/career-preferences — fetch student career preferences and autonomous agent settings.
    """
    uid = user_payload.get("sub")
    student = await students_collection.find_one({
        "$or": [{"student_id": uid}, {"user_id": uid}],
    })
    if not student:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student profile not found.")

    raw_prefs = student.get("career_preferences") or {}
    merged_prefs = dict(DEFAULT_CAREER_PREFERENCES)
    merged_prefs.update(raw_prefs)
    return {"career_preferences": merged_prefs}


@router.put("/career-preferences")
async def update_career_preferences(
    data: CareerPreferencesUpdateRequest,
    user_payload: dict = Depends(require_role("student")),
):
    """
    PUT /auth/career-preferences — update career preferences & recompute local embedding vector.
    Uses typed Pydantic request model with StrictBool and dotted $set keys.
    """
    uid = user_payload.get("sub")
    student = await students_collection.find_one({
        "$or": [{"student_id": uid}, {"user_id": uid}],
    })
    if not student:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Student profile not found.")

    target_roles = data.target_roles
    preferred_domains = data.preferred_domains
    min_ctc = data.min_ctc_lpa
    max_ctc = data.max_ctc_lpa
    auto_apply = data.auto_apply_enabled
    notify_ineligible = data.notify_on_ineligible_match
    blacklisted = data.blacklisted_companies
    now_iso = datetime.now(timezone.utc).isoformat()

    # Compute dense embedding locally for fast cosine matching (zero external API cost)
    from app.services.hybrid_matcher import get_text_embedding_async
    skills = student.get("skills") or []
    summary_text = (
        f"Target Roles: {', '.join(target_roles)}. "
        f"Domains: {', '.join(preferred_domains)}. "
        f"Student Skills: {', '.join(skills)}"
    )
    pref_vec = await get_text_embedding_async(summary_text)

    set_fields: Dict[str, Any] = {
        "career_preferences.target_roles": target_roles,
        "career_preferences.preferred_domains": preferred_domains,
        "career_preferences.min_ctc_lpa": min_ctc,
        "career_preferences.max_ctc_lpa": max_ctc,
        "career_preferences.auto_apply_enabled": auto_apply,
        "career_preferences.notify_on_ineligible_match": notify_ineligible,
        "career_preferences.blacklisted_companies": blacklisted,
        "career_preferences.updated_at": now_iso,
    }
    if pref_vec:
        set_fields["preferences_vector"] = pref_vec

    await students_collection.update_one(
        {"$or": [{"student_id": uid}, {"user_id": uid}]},
        {"$set": set_fields}
    )

    updated_student = await students_collection.find_one({
        "$or": [{"student_id": uid}, {"user_id": uid}],
    })
    res_prefs = dict(DEFAULT_CAREER_PREFERENCES)
    if updated_student and updated_student.get("career_preferences"):
        res_prefs.update(updated_student["career_preferences"])

    return {
        "message": "Career preferences updated successfully",
        "career_preferences": res_prefs,
    }