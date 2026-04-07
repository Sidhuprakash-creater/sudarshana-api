import requests
import json
try:
    response = requests.post("http://localhost:8000/api/check", json={"text": "modi is dead", "target_language": "English"})
    with open('output.json', 'w', encoding='utf-8') as f:
        json.dump(response.json(), f, indent=2)
except Exception as e:
    with open('output.json', 'w', encoding='utf-8') as f:
        json.dump({'error': str(e)}, f, indent=2)
