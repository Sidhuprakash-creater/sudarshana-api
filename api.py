from fastapi import FastAPI, HTTPException, UploadFile, File
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from typing import Optional, List, Dict, Any
from utils.classifier import MurilDetector
from utils.llm_manager import analyze_claim_with_llm
from utils.search import search_news
from dotenv import load_dotenv
import time
import os
import json
import tempfile

load_dotenv()

app = FastAPI(title="SUDARSHANA API")

# Caching for Early Warnings
_early_warnings_cache = {}
CACHE_TTL = 3600 # 1 hour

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

class WarningResponse(BaseModel):
    title: str
    description: str
    region: str
    is_real_alert: bool = True

class APKResponse(BaseModel):
    package_name: str
    app_name: str
    version: str
    risk_score: int
    verdict: str  # "SAFE", "WARNING", "HIGH_RISK"
    suspicious_permissions: List[str]
    all_permissions: List[str]
    analysis_summary: str

DANGEROUS_PERMS = {
    "android.permission.READ_SMS": "Can read your private text messages (OTP theft risk).",
    "android.permission.RECEIVE_SMS": "Can intercept incoming SMS (OTP theft risk).",
    "android.permission.RECORD_AUDIO": "Can record your voice without your knowledge.",
    "android.permission.CAMERA": "Can take photos/videos without your knowledge.",
    "android.permission.READ_CALL_LOG": "Can see who you talk to and when.",
    "android.permission.PROCESS_OUTGOING_CALLS": "Can redirect or monitor your calls.",
    "android.permission.READ_CONTACTS": "Can steal your contacts list.",
    "android.permission.ACCESS_FINE_LOCATION": "Can track your exact location.",
    "android.permission.SYSTEM_ALERT_WINDOW": "Can draw over other apps (Phishing/Overlay risk).",
    "android.permission.BIND_ACCESSIBILITY_SERVICE": "Highest risk: Can control your screen and steal data.",
    "android.permission.INSTALL_PACKAGES": "Can install other malicious apps.",
    "android.permission.REQUEST_INSTALL_PACKAGES": "Can prompt you to install unknown apps.",
    "android.permission.QUERY_ALL_PACKAGES": "Can see all other apps installed on your phone."
}

@app.get("/api/early_warnings", response_model=List[WarningResponse])
def get_early_warnings(region: str = "India", target_language: str = "English"):
    global _early_warnings_cache
    current_time = time.time()
    cache_key = f"{region}_{target_language}"
    
    # Check cache
    if cache_key in _early_warnings_cache:
        cached_data, timestamp = _early_warnings_cache[cache_key]
        if current_time - timestamp < CACHE_TTL:
            return cached_data

    from groq import Groq
    from tavily import TavilyClient
    
    try:
        t_client = TavilyClient(api_key=os.getenv("TAVILY_API_KEY"))
        search_res = t_client.search(
            query=f"latest viral fake news hoax debunked today in {region}",
            search_depth="advanced",
            max_results=3
        )
        context = json.dumps(search_res.get('results', []))
        
        g_client = Groq(api_key=os.getenv("GROQ_API_KEY"))
        prompt = f"""
        Based on the following recent news search results about debunked fake news in {region}:
        {context}
        
        Identify the top 1 or 2 most critical viral fake news claims currently circulating.
        
        IMPORTANT: Your output MUST be in the language: {target_language}.
        
        Return ONLY a JSON array of objects with keys: 
        "title" (short catchy alert title in {target_language}), 
        "description" (1-2 sentences explaining why it's fake in {target_language}), 
        "region",
        "is_real_alert" (Boolean: true if this is a real specific viral fake news, false if no results were found and this is a general warning).
        
        If there are no results, return a generic warning in {target_language} about staying vigilant online with "is_real_alert": false.
        """
        
        chat_completion = g_client.chat.completions.create(
            messages=[{"role": "user", "content": prompt}],
            model="llama-3.1-8b-instant",
            temperature=0.1,
        )
        content = chat_completion.choices[0].message.content
        if content.startswith("```json"):
             content = content.split("```json")[1].split("```")[0].strip()
        elif content.startswith("```"):
             content = content.split("```")[1].split("```")[0].strip()
             
        data = json.loads(content)
        
        # Save to cache
        _early_warnings_cache[cache_key] = (data, current_time)
        return data
    except Exception as e:
        print(f"Early warning fetch error: {e}")
        # Return fallback in a generic way or attempt to provide basic text
        return [{
            "title": "Stay Vigilant",
            "description": "Always verify WhatsApp forwards using Sudarshana AI before believing them.",
            "region": region,
            "is_real_alert": False
        }]

@app.post("/api/analyze_apk", response_model=APKResponse)
async def analyze_apk(file: UploadFile = File(...)):
    print(f">>> RECEIVING APK ANALYSIS REQUEST: {file.filename}")
    
    import pyaxmlparser
    
    # Save uploaded file to a temporary location
    try:
        suffix = os.path.splitext(file.filename)[1] if file.filename else ".apk"
        with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as tmp:
            content = await file.read()
            tmp.write(content)
            tmp_path = tmp.name
            
        apk = pyaxmlparser.APK(tmp_path)
        
        package_name = apk.package or "Unknown"
        app_name = apk.application or "Unknown"
        version = apk.version_name or "1.0"
        permissions = apk.get_permissions()
        
        suspicious = []
        for p in permissions:
            if p in DANGEROUS_PERMS:
                suspicious.append(f"{p}: {DANGEROUS_PERMS[p]}")
        
        # Risk Scoring logic
        risk_score = 0
        if suspicious:
            risk_score = min(100, len(suspicious) * 15)
            # Critical multipliers
            if any("ACCESSIBILITY" in p for p in permissions): risk_score = max(risk_score, 85)
            if any("SYSTEM_ALERT_WINDOW" in p for p in permissions) and any("SMS" in p for p in permissions):
                risk_score = max(risk_score, 95)
        
        verdict = "SAFE"
        if risk_score >= 70: verdict = "HIGH_RISK"
        elif risk_score >= 30: verdict = "WARNING"
        
        summary = f"Detected {len(suspicious)} suspicious permissions."
        if verdict == "HIGH_RISK":
            summary = "⚠️ CRITICAL RISK: This app has extremely dangerous permissions commonly used by spyware or banking trojans."
        elif verdict == "WARNING":
            summary = "Be careful. This app can access sensitive data that it might not need."
        else:
            summary = "This app seems to have a standard permission profile."
            
        os.unlink(tmp_path) # Clean up
        
        return APKResponse(
            package_name=package_name,
            app_name=app_name,
            version=version,
            risk_score=risk_score,
            verdict=verdict,
            suspicious_permissions=suspicious,
            all_permissions=permissions,
            analysis_summary=summary
        )
        
    except Exception as e:
        print(f"!!! APK ANALYSIS ERROR: {e}")
        if 'tmp_path' in locals(): os.unlink(tmp_path)
        raise HTTPException(status_code=500, detail=f"APK Analysis Failed: {str(e)}")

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
    
    EXTREMELY DETAILED EXPLANATION REQUIREMENT:
    Your "explanation" field must be HIGHLY detailed and thoroughly descriptive. 
    1. First, describe exactly what is visually happening in the underlying image.
    2. Then, breakdown the claims written on or associated with the image.
    3. State if it is mathematically, visually, or logically manipulated (like deepfakes or altered text).
    4. Provide the exact truth in simple, easy-to-understand language without complex jargon.
    
    Provide your response exactly as a JSON object with these keys:
    {{
        "status": "TRUE/FALSE/UNVERIFIED",
        "label": "Translated Label in {target_lang}",
        "score": "Credibility score (0 to 100). 0 if FALSE, 100 if TRUE.",
        "extracted_claim": "The main claim or description of the image in {target_lang}",
        "explanation": "A HIGHLY DETAILED, POINT-WISE explanation following the 4 steps described above, in {target_lang}.",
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
            model="llava-v1.5-7b-4096-preview",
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
        print(f"!!! GROQ VISION FATAL ERROR: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Groq Vision Error: {str(e)}")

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
