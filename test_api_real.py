import base64
import requests

import io
from PIL import Image

image = Image.new('RGB', (100, 100), color = 'red')
img_byte_arr = io.BytesIO()
image.save(img_byte_arr, format='JPEG')
img_byte_arr = img_byte_arr.getvalue()
dummy_image = base64.b64encode(img_byte_arr).decode('utf-8')

response = requests.post(
    "http://127.0.0.1:8000/api/analyze_image",
    json={"image": dummy_image, "target_language": "English"}
)
print(response.status_code)
try:
    print(response.json())
except:
    print(response.text)
