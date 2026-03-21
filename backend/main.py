import sys
import json
from google.oauth2 import id_token
from google.auth.transport import requests
from google.auth.exceptions import InvalidValue

GOOGLE_CLIENT_ID = "735272798858-5ifo6j63pfbs0560s1qhe9tf1hvdjbk8.apps.googleusercontent.com"

token = sys.argv[1]

try:
    payload = id_token.verify_oauth2_token(
        token,
        requests.Request(),
        GOOGLE_CLIENT_ID,
    )
except InvalidValue as e:
    print(f"ERROR: {e}")
    exit(1)

print(json.dumps(payload, indent=4))

