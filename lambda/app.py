from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from routes.auth import router as auth_router
from routes.tasks import router as tasks_router

app = FastAPI()

app.include_router(auth_router)
app.include_router(tasks_router)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        "http://127.0.0.1:7357",             # local Flutter web
    ],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

