import base64
import requests

with open('data/sample_messages.json', 'rb') as f:
    pass

dummy_image = "/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA="

response = requests.post(
    "http://127.0.0.1:8000/api/analyze_image",
    json={"image": dummy_image, "target_language": "English"}
)
print(response.status_code)
try:
    print(response.json())
except:
    print(response.text)
