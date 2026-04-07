import os
from groq import Groq
import base64
from dotenv import load_dotenv

load_dotenv()
client = Groq(api_key=os.environ.get("GROQ_API_KEY"))

with open('data/sample_messages.json', 'rb') as f:
    pass # just need some bytes, let's create a dummy 1x1 jpeg
    
dummy_jpeg_b64 = "/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA="

try:
    chat_completion = client.chat.completions.create(
        messages=[
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": "What is this? Output JSON"},
                    {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{dummy_jpeg_b64}"}}
                ],
            }
        ],
        model="meta-llama/llama-4-scout-17b-16e-instruct",
        temperature=0.1,
    )
    print(chat_completion.choices[0].message.content)
except Exception as e:
    import traceback
    traceback.print_exc()
