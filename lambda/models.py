from pydantic import BaseModel
from datetime import datetime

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


