from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from typing import Optional, List, Dict, Any
from utils.classifier import MurilDetector
from utils.llm_manager import analyze_claim_with_llm
from utils.search import search_news
from dotenv import load_dotenv

load_dotenv()

app = FastAPI(title="SUDARSHANA API")

# Setup CORS for Flutter web / emulator access
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

classifier = MurilDetector()

@app.get("/")
def root():
    return {"status": "online", "service": "SUDARSHANA AI Truth Verification API", "version": "1.0.0"}

class CheckRequest(BaseModel):
    text: str
    target_language: str = "English"

class CheckResponse(BaseModel):
    is_suspicious_muril: bool
    muril_score: float
    status: str
    label: str
    credibility_score: int
    extracted_claim: str
    explanation: str
    suspicious_phrases: List[str]
    sources: List[Dict[str, Any]]

@app.post("/api/analyze_image", response_model=CheckResponse)
def analyze_image(request: Dict[str, Any]):
    print(">>> RECEIVING IMAGE ANALYSIS REQUEST")
    base64_image = request.get("image")
    target_lang = request.get("target_language", "English")
    if not base64_image:
        print("!!! ERROR: No image data provided")
        raise HTTPException(status_code=400, detail="No image data provided")
    
    print(f"--- Processing image analysis (target: {target_lang}), base64 head/tail: {base64_image[:20]}...{base64_image[-20:]}")
    from groq import Groq
    import os
    import json
    client = Groq(api_key=os.environ.get("GROQ_API_KEY"))
    
    prompt = f"""
    You are MisinfoGuard, a highly accurate fact-checker analyzing an image.
    Carefully look at the image and evaluate its safety, truthfulness, and content.
    If it contains a claim, news, or forward, fact-check it.
    If it is a normal safe photo or verified truth, consider it TRUE.
    If it contains graphic, harmful, scam, or fake news, consider it FALSE.
    If it cannot be verified, consider it UNVERIFIED.
    
    Provide your response exactly as a JSON object with these keys:
    {{
        "status": "TRUE/FALSE/UNVERIFIED",
        "label": "Translated Label in {target_lang}",
        "score": "Credibility score (0 to 100). 0 if FALSE, 100 if TRUE.",
        "extracted_claim": "The main claim or description of the image in {target_lang}",
        "explanation": "A DETAILED POINT-WISE explanation of why it is safe/true or fake in {target_lang}.",
        "suspicious_phrases": ["Phrase 1", "Phrase 2"]
    }}
    Output ONLY the valid JSON object. Do not wrap in markdown tags like ```json.
    """
    
    try:
        chat_completion = client.chat.completions.create(
            messages=[
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": prompt},
                        {
                            "type": "image_url",
                            "image_url": {
                                "url": f"data:image/jpeg;base64,{base64_image}",
                            },
                        },
                    ],
                }
            ],
            model="llama-3.2-11b-vision-preview",
            temperature=0.1,
        )
        content = chat_completion.choices[0].message.content
        # Sometimes models wrap in markdown despite instructions
        if content.startswith("```json"):
            content = content.split("```json")[1].split("```")[0].strip()
        elif content.startswith("```"):
            content = content.split("```")[1].split("```")[0].strip()
            
        data = json.loads(content)
        
        status = data.get("status", "UNVERIFIED").upper()
        if status == "TRUE":
            status = "REAL"
        elif status == "FALSE":
            status = "FAKE"
        else:
            status = "SUSPICIOUS"
        
        return {
            "is_suspicious_muril": False,
            "muril_score": 0.0,
            "status": status,
            "label": data.get("label", "SUSPICIOUS"),
            "credibility_score": int(data.get("score", 50)),
            "extracted_claim": str(data.get("extracted_claim", "Image Content")),
            "explanation": str(data.get("explanation", "Analyzed the image.")),
            "suspicious_phrases": data.get("suspicious_phrases", []),
            "sources": []
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Groq Vision Error: {e}")

@app.post("/api/check", response_model=CheckResponse)
def check_misinfo(request: CheckRequest):
    print(f">>> RECEIVING TEXT CHECK REQUEST: {request.text[:30]}...")
    text = request.text
    target_lang = request.target_language
    
    if not text.strip():
        print("!!! ERROR: Text cannot be empty")
        raise HTTPException(status_code=400, detail="Text cannot be empty")
        
    print("--- Running MuRIL classifier...")
    is_suspicious_muril, muril_score = classifier.is_suspicious(text)
    
    print("--- Running Tavily Search...")
    search_results = search_news(text)
    
    print(f"--- Search done (found {len(search_results)} results). Running LLM analysis...")
    llm_response = analyze_claim_with_llm(text, search_results, target_lang)
    print(">>> Text Analysis COMPLETE.")
    
    status = llm_response.get("status", "SUSPICIOUS").upper()
    label = llm_response.get("label", status)
    
    # Safety checks
    phrases = llm_response.get("suspicious_phrases", [])
    if not isinstance(phrases, list):
        phrases = []
        
    score = llm_response.get("score", 0)
    if not isinstance(score, (int, float)):
        score = 0
        
    return {
        "is_suspicious_muril": bool(is_suspicious_muril),
        "muril_score": float(muril_score),
        "status": status,
        "label": label,
        "credibility_score": int(score),
        "extracted_claim": str(llm_response.get("extracted_claim", "N/A")),
        "explanation": str(llm_response.get("explanation", "N/A")),
        "suspicious_phrases": [str(p) for p in phrases],
        "sources": search_results
    }
