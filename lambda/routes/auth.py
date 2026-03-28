from fastapi import HTTPException, Cookie, Response
from fastapi import APIRouter
from google.oauth2 import id_token
from google.auth.transport import requests as google_requests
from jose import JWTError
from pydantic import BaseModel
import os
from auth import create_session_token, SESSION_DURATION_DAYS, verify_session_token

router = APIRouter(prefix="/auth")

# --- Config ---
GOOGLE_CLIENT_ID = os.environ["GOOGLE_CLIENT_ID"]
IS_PRODUCTION = os.environ.get("ENV") == "production"
# JWT_SECRET = os.environ["JWT_SECRET"]
# JWT_ALGORITHM = "HS256"
# SESSION_DURATION_DAYS = 30

print(f"{IS_PRODUCTION = }")

# --- Models ---
class SignInRequest(BaseModel):
    idToken: str


# --- Routes ---
@router.post("/session")
async def create_session(body: SignInRequest, response: Response):
    # 1. Verify the Google idToken
    try:
        payload = id_token.verify_oauth2_token(
            body.idToken,
            google_requests.Request(),
            GOOGLE_CLIENT_ID,
        )
    except ValueError as e:
        raise HTTPException(status_code=401, detail=f"Invalid Google token: {e}")

    # 2. Issue your own session JWT
    session_token = create_session_token(dict(payload))

    # 3. Set it as an httpOnly cookie
    response.set_cookie(
        key="session",
        value=session_token,
        httponly=True,
        secure=IS_PRODUCTION,   # True in production (HTTPS), False for local dev
        samesite="lax",
        max_age=SESSION_DURATION_DAYS * 24 * 60 * 60,
    )

    return {"email": payload["email"], "name": payload["name"]}


@router.get("/session")
async def get_session(session: str | None = Cookie(default=None)):
    if not session:
        raise HTTPException(status_code=401, detail="No session")

    try:
        payload = verify_session_token(session)
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired session")

    return {"email": payload["email"], "name": payload["name"], "sub": payload["sub"]}


@router.post("/signout")
async def signout(response: Response):
    response.delete_cookie(key="session", httponly=True, samesite="lax")
    return {"ok": True}
