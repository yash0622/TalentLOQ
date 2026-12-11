import re
import secrets
import string
import hashlib
import logging
import bcrypt
from datetime import datetime
from typing import Optional
from app.config import settings

logger = logging.getLogger("talentloq.security")

def hash_password(password: str) -> str:
    """
    Generate a bcrypt hash for passwords.
    Never stores plaintext.
    """
    pwd_bytes = password.encode('utf-8')
    if len(pwd_bytes) > 72:
        pwd_bytes = pwd_bytes[:72]
    salt = bcrypt.gensalt()
    return bcrypt.hashpw(pwd_bytes, salt).decode('utf-8')

def verify_password(plain_password: str, hashed_password: str) -> bool:
    """
    Verify a raw password against the stored bcrypt hash.
    Also falls back to PBKDF2 for legacy hashes if needed.
    """
    try:
        pwd_bytes = plain_password.encode('utf-8')
        if len(pwd_bytes) > 72:
            pwd_bytes = pwd_bytes[:72]
        return bcrypt.checkpw(pwd_bytes, hashed_password.encode('utf-8'))
    except Exception:
        # Fallback to PBKDF2 verification if needed
        try:
            salt_hex, hash_hex = hashed_password.split('$')
            salt = bytes.fromhex(salt_hex)
            pwd_hash = hashlib.pbkdf2_hmac(
                'sha256',
                plain_password.encode('utf-8'),
                salt,
                100000
            )
            import hmac
            return hmac.compare_digest(pwd_hash.hex(), hash_hex)
        except Exception:
            return False

def hash_token(token: str) -> str:
    """
    Generates SHA-256 hash for server-side token storage (refresh tokens & OTPs).
    """
    return hashlib.sha256(token.encode('utf-8')).hexdigest()

def generate_otp() -> str:
    """
    Generates a cryptographically secure 6-digit numeric OTP using secrets.
    """
    return ''.join(secrets.choice(string.digits) for _ in range(6))

def sanitize_text(text: str) -> str:
    """
    Sanitizes user-supplied text to prevent script injection and control character attacks.
    Strips <script> tags and ASCII control characters.
    """
    if not text:
        return ""
    # Strip <script>...</script> tags case-insensitively
    text = re.sub(r'<script.*?>.*?</script>', '', text, flags=re.IGNORECASE | re.DOTALL)
    # Strip all HTML tags
    text = re.sub(r'<[^>]*>', '', text)
    # Strip control characters except standard whitespace (\n, \r, \t)
    text = re.sub(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]', '', text)
    return text.strip()

def scrub_pii(text: str) -> str:
    """
    Minimizes PII by masking phone numbers and email addresses before sending data
    to external services or AI APIs.
    """
    if not text:
        return ""
    # Mask emails
    text = re.sub(r'[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z0-9-.]+', '[REDACTED_EMAIL]', text)
    # Mask 10-12 digit phone numbers (with optional country codes)
    text = re.sub(r'(?:\+?91[\s-]?)?[6-9]\d{9}', '[REDACTED_PHONE]', text)
    text = re.sub(r'\b(?:\+?\d{1,3}[\s-]?)?\(?\d{3}\)?[\s.-]?\d{3}[\s.-]?\d{4}\b', '[REDACTED_PHONE]', text)
    return text

def verify_captcha(captcha_token: str) -> bool:
    """
    Verifies user-supplied CAPTCHA token (e.g. Cloudflare Turnstile / Google reCAPTCHA).
    Controlled by settings.CAPTCHA_ENABLED.
    """
    if not getattr(settings, "CAPTCHA_ENABLED", True):
        logger.warning("[SECURITY] CAPTCHA verification bypassed because CAPTCHA_ENABLED=False in settings.")
        return bool(captcha_token and len(captcha_token.strip()) > 0)

    if not captcha_token or not captcha_token.strip():
        return False

    secret_key = getattr(settings, "CAPTCHA_SECRET_KEY", None)
    is_placeholder = not secret_key or secret_key == "mock-captcha-secret-key" or secret_key.startswith("replace_with_")
    if is_placeholder:
        # In test/dev environment without a real secret key, disallow trivial bypass tokens
        if captcha_token.lower() in ["dummy", "test", "bypass", "12345"]:
            return False
        return len(captcha_token.strip()) >= 20

    endpoint = "https://www.google.com/recaptcha/api/siteverify" if secret_key.startswith("6L") else "https://challenges.cloudflare.com/turnstile/v0/siteverify"
    try:
        import urllib.request
        import urllib.parse
        import json

        data = urllib.parse.urlencode({
            "secret": secret_key,
            "response": captcha_token,
        }).encode("utf-8")
        req = urllib.request.Request(
            endpoint,
            data=data,
            headers={"User-Agent": "TalentLOQ-Auth/1.0"}
        )
        with urllib.request.urlopen(req, timeout=3) as response:
            res_data = json.loads(response.read().decode("utf-8"))
            return bool(res_data.get("success", False))
    except Exception as e:
        logger.error(f"[SECURITY] CAPTCHA verification error: {e}")
        return False

def _dispatch_smtp_email(to_email: str, subject: str, text_content: str, html_content: Optional[str] = None) -> None:
    """Shared async/threadpool SMTP dispatcher used by OTP and security alert emails."""
    if not (settings.SMTP_USER and settings.SMTP_PASSWORD):
        return
    try:
        import asyncio
        import smtplib
        from email.mime.text import MIMEText
        from email.mime.multipart import MIMEMultipart

        message = MIMEMultipart("alternative")
        message["Subject"] = subject
        message["From"] = settings.SMTP_FROM_EMAIL
        message["To"] = to_email
        message.attach(MIMEText(text_content, "plain"))
        if html_content:
            message.attach(MIMEText(html_content, "html"))

        def _send():
            try:
                with smtplib.SMTP(settings.SMTP_HOST, settings.SMTP_PORT, timeout=10) as server:
                    if settings.SMTP_TLS:
                        server.starttls()
                    server.login(settings.SMTP_USER, settings.SMTP_PASSWORD)
                    server.sendmail(settings.SMTP_FROM_EMAIL, [to_email], message.as_string())
                logger.info(f"Sent email '{subject}' to {to_email} via SMTP")
            except Exception as ex:
                logger.error(f"Failed to send email via SMTP in thread: {ex}")

        try:
            loop = asyncio.get_running_loop()
            loop.run_in_executor(None, _send)
        except RuntimeError:
            _send()
    except Exception as e:
        logger.error(f"Failed to schedule email via SMTP: {e}")

def send_recruiter_login_alert(ip: str, device: str, timestamp: datetime) -> None:
    """
    Real-time alerting utility triggered on EVERY successful recruiter login.
    Logs security alert and emails ADMIN_ALERT_EMAIL when SMTP is configured.
    """
    alert_msg = (
        f"[SECURITY ALERT] Recruiter Login Detected!\n"
        f"Recruiter Account: {settings.RECRUITER_EMAIL}\n"
        f"IP Address:        {ip}\n"
        f"Device / Agent:    {device}\n"
        f"Timestamp:         {timestamp.isoformat()}\n"
        f"Admin Alert Target: {settings.ADMIN_ALERT_EMAIL}"
    )
    logger.warning(alert_msg)
    _dispatch_smtp_email(
        to_email=settings.ADMIN_ALERT_EMAIL,
        subject="TalentLOQ Security Alert: Recruiter Login Detected",
        text_content=alert_msg,
    )

def send_otp_email(email: str, otp: str) -> None:
    """
    Sends OTP email to the user via SMTP if configured, or logs to console for local testing.
    """
    msg = f"[OTP SERVICE] Sent OTP to {email} (Expires in {settings.TEMP_TOKEN_EXPIRE_MINUTES} mins)"
    logger.info(msg)
    if settings.SHOW_DEV_OTP:
        print("\n" + "=" * 60, flush=True)
        print(f"  🔑 RECRUITER OTP FOR {email}: {otp}", flush=True)
        print(f"  {msg}", flush=True)
        print("=" * 60 + "\n", flush=True)

    text_content = f"Your Talentloq OTP code is: {otp}\nExpires in {settings.TEMP_TOKEN_EXPIRE_MINUTES} minutes."
    html_content = f"""
    <html>
      <body style="font-family: Arial, sans-serif; padding: 20px; color: #333;">
        <h2 style="color: #4F46E5;">Talentloq Authentication</h2>
        <p>Your one-time verification code is:</p>
        <div style="background: #F3F4F6; padding: 15px; border-radius: 8px; font-size: 28px; font-weight: bold; letter-spacing: 4px; display: inline-block; color: #1F2937;">
          {otp}
        </div>
        <p style="margin-top: 15px; color: #6B7280; font-size: 14px;">This code will expire in {settings.TEMP_TOKEN_EXPIRE_MINUTES} minutes.</p>
      </body>
    </html>
    """
    _dispatch_smtp_email(
        to_email=email,
        subject=f"Talentloq Verification Code: {otp}",
        text_content=text_content,
        html_content=html_content,
    )

