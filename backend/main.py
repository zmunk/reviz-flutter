from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from auth import router as auth_router
from tasks import router as tasks_router

app = FastAPI()

app.include_router(auth_router)
app.include_router(tasks_router)

# --- CORS (required for Flutter web cross-origin requests with cookies) ---
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://127.0.0.1:7357"],  # your Flutter web origin
    allow_credentials=True,  # required for cookies
    allow_methods=["*"],
    allow_headers=["*"],
)



