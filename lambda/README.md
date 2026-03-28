# Testing

Set variables:
- JWT_SECRET 
- GOOGLE_CLIENT_ID
- IS_PRODUCTION ('true' or 'false')

Run api:

    mise set -E local JWT_SECRET=...
    uv run uvicorn app:app --reload --port 8000

# Generating JWT_SECRET

    python -c "import secrets; print(secrets.token_hex(32))"

# Making requests

```bash
# sign in
xh POST :8000/auth/session idToken=eyJh... --session=local

# check session
xh GET :8000/auth/session --session=local

# sign out
xh POST :8000/auth/signout --session=local
```

