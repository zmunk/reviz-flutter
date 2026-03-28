from fastapi import HTTPException, Cookie
from jose import jwt, JWTError
from datetime import datetime, timedelta, timezone
import os

JWT_SECRET = os.environ["JWT_SECRET"]
JWT_ALGORITHM = "HS256"
SESSION_DURATION_DAYS = 30


def create_session_token(payload: dict) -> str:
    expire = datetime.now(timezone.utc) + timedelta(days=SESSION_DURATION_DAYS)
    return jwt.encode(
        {
            "sub": payload["sub"],
            "email": payload["email"],
            "name": payload["name"],
            "exp": expire,
        },
        JWT_SECRET,
        algorithm=JWT_ALGORITHM,
    )


def verify_session_token(token: str) -> dict:
    return jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])


def get_current_user(session: str | None = Cookie(default=None)) -> str:
    """
    Usage:
    ```
    @router.get("")
    async def get_tasks(user_id: str = Depends(get_current_user)):
        # user_id is ready to use
        ...
    ```
    """
    if not session:
        raise HTTPException(status_code=401, detail="No session")
    try:
        payload = verify_session_token(session)
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired session")
    return payload["sub"]
