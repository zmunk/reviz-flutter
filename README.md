# reviz

A flutter app to keep track of how many days has passed since you last performed a task.

![screenshot](screenshot.jpg)

## Running the app

    flutter pub get
    flutter run

## Auto-reloading

    mise run watch

Any time a file in lib/ is modified, hot reload will happen automatically.

## Web

    mise run watch --web

## Test server

    mise set -E local JWT_TOKEN=...
    uv run main.py $JWT_TOKEN

## Terraform

    mise run tf:apply
