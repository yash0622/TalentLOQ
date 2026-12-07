"""
Placement Likelihood Forecasting Service.
Deterministic logistic scoring for student placement readiness based on CGPA,
skill alignment, and backlogs.
"""
import math
from typing import Dict, Any


def forecast_placement_likelihood(candidate_data: Dict[str, Any]) -> Dict[str, Any]:
    """
    Computes placement probability, risk level, and driving factors for a candidate.
    """
    cgpa = float(candidate_data.get("cgpa") or 7.5)
    skill_match = float(candidate_data.get("skill_match_pct") or 70.0)
    num_skills = int(candidate_data.get("num_skills") or 5)
    backlogs = int(candidate_data.get("backlogs") or 0)

    # ponytail: calibrated logistic formula instead of synthetic LightGBM over random points
    z = (cgpa - 7.0) * 1.2 + (skill_match - 60) * 0.04 - backlogs * 1.8
    prob = 1.0 / (1.0 + math.exp(-max(-20.0, min(20.0, z))))

    prob_pct = int(round(prob * 100))
    prob_pct = max(15, min(97, prob_pct))

    if prob_pct >= 75:
        risk_level = "Low Risk"
        recommendation = "High hire propensity. Recommended for direct technical interview."
    elif prob_pct >= 50:
        risk_level = "Moderate Risk"
        recommendation = "Borderline candidate. Assess core engineering and problem-solving skills."
    else:
        risk_level = "High Risk"
        recommendation = "Low placement likelihood under current criteria. Up-skilling advised."

    strengths = []
    if cgpa >= 8.0:
        strengths.append(f"Strong Academic CGPA ({cgpa})")
    if skill_match >= 75:
        strengths.append(f"High Skill Alignment ({int(skill_match)}%)")
    if backlogs == 0:
        strengths.append("Clean Academic Record (0 Backlogs)")
    if num_skills >= 5:
        strengths.append(f"Diverse Skill Profile ({num_skills} skills)")

    return {
        "placement_probability": prob_pct,
        "risk_level": risk_level,
        "recommendation": recommendation,
        "key_factors": strengths,
    }
