import uuid
from fastapi import APIRouter, Depends
from models import Task, TaskUpdate, TasksReorder
from db import DatabaseBackend, SqliteDatabaseBackend, DynamoDatabaseBackend

from auth import get_current_user

router = APIRouter(prefix="/tasks")

db: DatabaseBackend = DynamoDatabaseBackend()
# db: DatabaseBackend = SqliteDatabaseBackend()

# -- Routes --

@router.get("")
async def get_tasks(user_id: str = Depends(get_current_user)):
    return db.get_tasks(user_id)


@router.post("/add", status_code=201)
async def create_task(body: Task, user_id: str = Depends(get_current_user)):
    db.add_task(user_id, body)


@router.delete("/{task_id}")
async def delete_task(task_id: str, user_id: str = Depends(get_current_user)):
    db.delete_task(user_id, task_id)


@router.put("/{task_id}")
async def update_task(
    task_id: str,
    body: TaskUpdate,
    user_id: str = Depends(get_current_user),
):
    db.update_task(user_id, task_id, body)


@router.post("/reorder")
async def reorder_tasks(body: TasksReorder, user_id: str = Depends(get_current_user)):
    db.set_tasks_order(user_id, body.orderedIds)
