from fastapi import APIRouter, Depends
from pydantic import BaseModel
from datetime import datetime, timedelta

from auth import get_current_user

router = APIRouter(prefix="/tasks")

# -- Models --

class Task(BaseModel):
    id: str
    name: str
    page: str
    date: datetime

class TaskUpdate(BaseModel):
    name: str | None = None
    page: str | None = None
    date: datetime | None = None

class TasksReorder(BaseModel):
    orderedIds: list[str]

# -- Routes --
 
@router.post("/add", status_code=201)
async def create_task(body: Task):
    # TODO: add task to database
    return {"ok": True}

dummy_tasks = [
    Task(id='1', name="apples", date=(datetime.now() - timedelta(days=2)), page='1'),
    Task(id='2', name="bananas", date=datetime.now(), page='2'),
    Task(id='3', name="cranberries", date=datetime.now(), page='3'),
]

@router.get("")
async def get_tasks(user_id: str = Depends(get_current_user)):
    print(f"{user_id = }")

    # TODO: retrieve actual tasks
    tasks = [task.model_dump() for task in dummy_tasks]

    return tasks

@router.delete("/{task_id}")
async def delete_task(task_id: int):
    # TODO
    return {"ok": True}

@router.put("/{task_id}")
async def update_task(task_id: int, body: TaskUpdate):
    print(f"{body = }")
    # TODO
    # if name is not None, update name of task
    # if page is not None, update page of task
    # if date is not None, update date of task
    return {"ok": True}

@router.post("/reorder")
async def reorder_tasks(body: TasksReorder):
    print(f"{body = }")

    return {"ok": True}
