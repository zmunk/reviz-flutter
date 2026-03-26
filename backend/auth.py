from fastapi import FastAPI, HTTPException, Cookie, Response, Request
from fastapi.middleware.cors import CORSMiddleware
from google.oauth2 import id_token
from google.auth.transport import requests as google_requests
from jose import jwt, JWTError
from pydantic import BaseModel
from datetime import datetime, timedelta, timezone
import os

app = FastAPI()

# --- Config ---
GOOGLE_CLIENT_ID = os.environ["GOOGLE_CLIENT_ID"]
JWT_SECRET = os.environ["JWT_SECRET"]
JWT_ALGORITHM = "HS256"
SESSION_DURATION_DAYS = 30
IS_PRODUCTION = os.environ.get("ENV") == "production"

# --- CORS (required for Flutter web cross-origin requests with cookies) ---
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://127.0.0.1:7357"],  # your Flutter web origin
    allow_credentials=True,  # required for cookies
    allow_methods=["*"],
    allow_headers=["*"],
)


# --- Models ---
class SignInRequest(BaseModel):
    idToken: str


# --- JWT helpers ---
def create_session_token(payload: dict) -> str:
    expire = datetime.now(timezone.utc) + timedelta(days=SESSION_DURATION_DAYS)
    return jwt.encode(
        {"sub": payload["sub"], "email": payload["email"], "name": payload["name"], "exp": expire},
        JWT_SECRET,
        algorithm=JWT_ALGORITHM,
    )


def verify_session_token(token: str) -> dict:
    return jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])


# --- Routes ---
@app.post("/auth/session")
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

from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from fastapi import Depends

security = HTTPBearer(auto_error=False)

@app.get("/auth/session")
async def get_session(session: str | None = Cookie(default=None)):
    if not session:
        raise HTTPException(status_code=401, detail="No session")

    try:
        payload = verify_session_token(session)
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired session")

    return {"email": payload["email"], "name": payload["name"], "sub": payload["sub"]}

@app.post("/auth/signout")
async def signout(response: Response):
    response.delete_cookie(key="session", httponly=True, samesite="lax")
    return {"ok": True}

