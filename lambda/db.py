from typing import Protocol
from fastapi import HTTPException
import json
from models import Task, TaskUpdate
import boto3
from boto3.dynamodb.conditions import Key, Attr
from botocore.exceptions import ClientError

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

class DynamoDatabaseBackend(DatabaseBackend):
    """
    DynamoDB backend with two tables:

    tasks:
        PK: user_id (S)  — partition key
        SK: task_id (S)  — sort key
        name (S), page (S), date (S)

    task_order:
        PK: user_id (S)  — partition key
        order_json (S)   — JSON-serialised list[str]
    """

    def __init__(
        self,
        tasks_table: str = "tasks",
        order_table: str = "task_order",
        region: str = "us-east-1",
    ):
        self._dynamodb = boto3.resource("dynamodb", region_name=region)
        self._tasks = self._dynamodb.Table(tasks_table)
        self._order = self._dynamodb.Table(order_table)

    # ------------------------------------------------------------------
    # Internal helpers
    # ------------------------------------------------------------------

    def _get_order(self, user_id: str) -> list[str]:
        resp = self._order.get_item(Key={"user_id": user_id})
        item = resp.get("Item")
        return json.loads(item["order_json"]) if item else []

    def _set_order(self, user_id: str, order: list[str]) -> None:
        self._order.put_item(
            Item={"user_id": user_id, "order_json": json.dumps(order)}
        )

    # ------------------------------------------------------------------
    # Public interface
    # ------------------------------------------------------------------

    def get_tasks(self, user_id: str) -> list[Task]:
        resp = self._tasks.query(
            KeyConditionExpression=Key("user_id").eq(user_id)
        )
        task_map: dict[str, Task] = {}
        for item in resp.get("Items", []):
            task_map[item["task_id"]] = Task(
                id=item["task_id"],
                name=item["name"],
                page=item["page"],
                date=item["date"],
            )

        order = self._get_order(user_id)
        return [task_map[tid] for tid in order if tid in task_map]

    def add_task(self, user_id: str, task: Task) -> None:
        try:
            self._tasks.put_item(
                Item={
                    "user_id": user_id,
                    "task_id": task.id,
                    "name": task.name,
                    "page": task.page,
                    "date": task.date.isoformat(),
                },
                ConditionExpression=Attr("task_id").not_exists(),
            )
        except ClientError as e:
            if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
                raise HTTPException(
                    status_code=409, detail="Task with this id already exists"
                )
            raise

        order = self._get_order(user_id)
        order.append(task.id)
        self._set_order(user_id, order)

    def delete_task(self, user_id: str, task_id: str) -> None:
        try:
            self._tasks.delete_item(
                Key={"user_id": user_id, "task_id": task_id},
                ConditionExpression=Attr("task_id").exists(),
            )
        except ClientError as e:
            if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
                raise HTTPException(status_code=404, detail="Task not found")
            raise

        order = self._get_order(user_id)
        self._set_order(user_id, [tid for tid in order if tid != task_id])

    def update_task(self, user_id: str, task_id: str, update: TaskUpdate) -> None:
        expressions: list[str] = []
        attr_names: dict[str, str] = {}
        attr_values: dict[str, str] = {}

        if update.name is not None:
            expressions.append("#n = :name")
            attr_names["#n"] = "name"       # 'name' is a reserved word in DynamoDB
            attr_values[":name"] = update.name
        if update.page is not None:
            expressions.append("#p = :page")
            attr_names["#p"] = "page"
            attr_values[":page"] = update.page
        if update.date is not None:
            expressions.append("#d = :date")
            attr_names["#d"] = "date"
            attr_values[":date"] = update.date.isoformat()

        if not expressions:
            raise HTTPException(status_code=422, detail="No fields provided to update")

        try:
            self._tasks.update_item(
                Key={"user_id": user_id, "task_id": task_id},
                UpdateExpression="SET " + ", ".join(expressions),
                ExpressionAttributeNames=attr_names,
                ExpressionAttributeValues=attr_values,
                ConditionExpression=Attr("task_id").exists(),
            )
        except ClientError as e:
            if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
                raise HTTPException(status_code=404, detail="Task not found")
            raise

    def set_tasks_order(self, user_id: str, order: list[str]) -> None:
        if not order:
            self._set_order(user_id, order)
            return

        # Batch-fetch to verify every id belongs to this user
        keys = [{"user_id": user_id, "task_id": tid} for tid in order]
        resp = self._dynamodb.batch_get_item(
            RequestItems={
                self._tasks.name: {"Keys": keys, "ProjectionExpression": "task_id"}
            }
        )
        found_ids = {
            item["task_id"]
            for item in resp["Responses"].get(self._tasks.name, [])
        }
        missing = [tid for tid in order if tid not in found_ids]
        if missing:
            raise HTTPException(
                status_code=404, detail=f"Tasks not found: {missing}"
            )

        self._set_order(user_id, order)
