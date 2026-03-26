# Auth server

    python -c "import secrets; print(secrets.token_hex(32))"
    mise set -E local JWT_SECRET=...
    uv run uvicorn auth:app --reload --port 8000

## Test

```bash
# sign in
xh POST :8000/auth/session idToken=eyJh... --session=local

# check session
xh GET :8000/auth/session --session=local

# sign out
xh POST :8000/auth/signout --session=local
```

