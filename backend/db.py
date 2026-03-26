from typing import Protocol
from fastapi import HTTPException
from contextlib import contextmanager
import sqlite3
import json
from models import Task, TaskUpdate

class DatabaseBackend(Protocol):
    def get_tasks(self, user_id: str) -> list[Task]:
        ...

    def add_task(self, user_id: str, task: Task) -> None:
        ...

    def delete_task(self, user_id: str, task_id: str) -> None:
        ...

    def update_task(self, user_id: str, task_id: str, update: TaskUpdate) -> None:
        ...

    def set_tasks_order(self, user_id: str, order: list[str]) -> None:
        ...


class SqliteDatabaseBackend(DatabaseBackend):
    db_path = "tasks.db"

    def __init__(self):
        with sqlite3.connect(self.db_path) as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS tasks (
                    id      TEXT PRIMARY KEY,
                    user_id TEXT NOT NULL,
                    name    TEXT NOT NULL,
                    page    TEXT NOT NULL,
                    date    TEXT NOT NULL
                )
                """
            )
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS task_order (
                user_id    TEXT PRIMARY KEY,
                order_json TEXT NOT NULL DEFAULT '[]'
            )
            """
        )
        conn.execute(
            """
            CREATE INDEX IF NOT EXISTS idx_tasks_user_id ON tasks (user_id);
            """
        )
        conn.commit()

    @contextmanager
    def _connect(self):
        conn = sqlite3.connect(self.db_path, check_same_thread=False)
        conn.row_factory = sqlite3.Row
        try:
            yield conn
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

    def get_tasks(self, user_id: str):
        with self._connect() as db:
            rows = db.execute(
                "SELECT * FROM tasks WHERE user_id = ?", (user_id,)
            ).fetchall()
            task_map = {}
            for row in rows:
                task_map[row["id"]] = Task(
                    id=row["id"],
                    name=row["name"],
                    page=row["page"],
                    date=row["date"],
                )
            order = self.get_order(db, user_id)
            return [task_map[tid] for tid in order if tid in task_map]

    def get_order(self, db: sqlite3.Connection, user_id: str) -> list[str]:
        row = db.execute(
            "SELECT order_json FROM task_order WHERE user_id = ?", (user_id,)
        ).fetchone()
        return json.loads(row["order_json"]) if row else []

    def set_order(self, db: sqlite3.Connection, user_id: str, order: list[str]):
        db.execute(
            """
            INSERT INTO task_order (user_id, order_json) VALUES (?, ?)
            ON CONFLICT(user_id) DO UPDATE SET order_json = excluded.order_json
            """,
            (user_id, json.dumps(order)),
        )

    def add_task(self, user_id: str, task: Task):
        with self._connect() as db:
            try:
                db.execute(
                    "INSERT INTO tasks (id, user_id, name, page, date) VALUES (?, ?, ?, ?, ?)",
                    (task.id, user_id, task.name, task.page, task.date.isoformat()),
                )
            except sqlite3.IntegrityError:
                raise HTTPException(
                    status_code=409, detail="Task with this id already exists"
                )

            # Append to end of order list
            order = self.get_order(db, user_id)
            order.append(task.id)
            self.set_order(db, user_id, order)

            db.commit()

    def delete_task(self, user_id, task_id):
        with self._connect() as db:
            result = db.execute(
                "DELETE FROM tasks WHERE id = ? AND user_id = ?", (task_id, user_id)
            )
            if result.rowcount == 0:
                raise HTTPException(status_code=404, detail="Task not found")

            # Remove from order list
            order = self.get_order(db, user_id)
            self.set_order(db, user_id, [tid for tid in order if tid != task_id])

            db.commit()

    def update_task(self, user_id: str, task_id: str, update: TaskUpdate):
        with self._connect() as db:
            fields: dict = {}
            if update.name is not None:
                fields["name"] = update.name
            if update.page is not None:
                fields["page"] = update.page
            if update.date is not None:
                fields["date"] = update.date.isoformat()

            if not fields:
                raise HTTPException(
                    status_code=422, detail="No fields provided to update"
                )

            set_clause = ", ".join(f"{col} = ?" for col in fields)
            values = list(fields.values()) + [task_id, user_id]

            result = db.execute(
                f"UPDATE tasks SET {set_clause} WHERE id = ? AND user_id = ?", values
            )
            if result.rowcount == 0:
                raise HTTPException(status_code=404, detail="Task not found")

            db.commit()

    def set_tasks_order(self, user_id: str, order: list[str]):
        with self._connect() as db:
            # Verify all ids belong to this user
            placeholders = ",".join("?" * len(order))
            rows = db.execute(
                f"SELECT id FROM tasks WHERE id IN ({placeholders}) AND user_id = ?",
                (*order, user_id),
            ).fetchall()

            found_ids = {r["id"] for r in rows}
            missing = [tid for tid in order if tid not in found_ids]
            if missing:
                raise HTTPException(
                    status_code=404, detail=f"Tasks not found: {missing}"
                )

            self.set_order(db, user_id, order)
            db.commit()

