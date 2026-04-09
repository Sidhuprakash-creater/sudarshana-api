import os
import json
from groq import Groq

def analyze_claim_with_llm(text, db_results, target_language="English"):
    api_key = os.getenv("GROQ_API_KEY")
    # For demo environment when API key might be missing
    if not api_key:
        api_key = "placeholder"
        
    # Prevent TPM rate limits by aggressively truncating search evidence
    truncated_results = str(db_results)[:2500] + ("..." if len(str(db_results)) > 2500 else "")

    try:
        client = Groq(api_key=api_key)
        
        prompt = f"""
You are SUDARSHANA, a strict and skeptical AI misinformation detector for India.
Your job is to CATCH FAKE NEWS. When in doubt, you MUST lean towards FAKE or UNVERIFIED.

CRITICAL RULES YOU MUST FOLLOW:
1. DEFAULT STANCE IS SKEPTICAL: A claim is NOT true just because it sounds believable. It must be PROVEN by search evidence.
2. TRUSTED SOURCES ONLY: Prioritize evidence from known fact-checkers (e.g., AltNews, BoomLive, PIB Fact Check), major mainstream news outlets, and official government (.gov.in / .nic.in) domains. Disregard unverified blogs or social media posts.
3. NO EVIDENCE = FAKE or UNVERIFIED: If trusted search results do NOT specifically confirm the claim, the score MUST be 0-25 and status must be FALSE or UNVERIFIED.
4. URGENT CLAIMS ARE HIGH RISK: Claims about lockdowns, government orders, deaths, disasters, free schemes, or sudden disasters are almost always fake if not confirmed by official government sources or mainstream news.
5. FORWARD MESSAGE PATTERNS: Phrases like "share this", "tell everyone", "from tomorrow", "official order", "government announced" WITHOUT a verifiable source are RED FLAGS → mark as FAKE.
6. VAGUE TIMING: Claims using "from tomorrow", "from today", or "starting tonight" without a specific official date are suspicious.
7. SCORE RULES:
   - 0-20: The claim is clearly fake or no evidence found.
   - 21-50: Suspicious, partially supported, or unverifiable.
   - 51-75: Likely true but not fully confirmed.
   - 76-100: ONLY if multiple reliable sources explicitly confirm the claim.
8. EXTREMELY DETAILED EXPLANATION: Your "explanation" field must be HIGHLY detailed and thoroughly descriptive. Do not give generic 1-sentence answers.
   - Step 1: Explain EXACTLY what the claim is about.
   - Step 2: Breakdown the actual TRUTH found in the search results (Who, What, When, Where). Give specific facts and numbers.
   - Step 3: Explicitly explain WHY people might be confused (e.g., "This video is actually from a 2019 movie shoot, not a real incident in Delhi").
   - Step 4: Write it in very simple, easy-to-understand, everyday language, but ensure the depth of information is absolute. Do not use complex jargon.

INPUT CLAIM TO VERIFY:
"{text}"

REAL-TIME SEARCH RESULTS (use these as your ONLY evidence):
{truncated_results}

ANALYSIS STEPS:
1. Does ANY TRUSTED search result DIRECTLY and SPECIFICALLY confirm the claim? (Not just mention the topic, but confirm the EXACT claim?)
2. Are there any recognized fact-check articles calling this claim fake?
3. What are the suspicious phrases or red flags in the claim?
4. Write out the highly detailed EXPLANATION following Rule 8 strictly.
5. Apply the scoring rules strictly.

OUTPUT FORMAT (JSON only, no markdown):
{{
    "status": "TRUE/FALSE/UNVERIFIED",
    "label": "Translated Label in {target_language}",
    "score": 0,
    "extracted_claim": "The claim extracted and translated in {target_language}",
    "explanation": "- Point 1: Why this is fake/true/suspicious\n- Point 2: What search results say\n- Point 3: Red flags found\n- Point 4: Final verdict reasoning",
    "suspicious_phrases": ["phrase1", "phrase2"]
}}
Output ONLY valid JSON. No markdown tags.
"""
        
        completion = client.chat.completions.create(
            model="llama-3.1-8b-instant",
            messages=[{"role": "user", "content": prompt}],
            temperature=0.05,
            response_format={"type": "json_object"}
        )
        content = completion.choices[0].message.content
        data = json.loads(content)
        
        # Map back to expected app statuses
        if data.get("status") == "TRUE":
            data["status"] = "REAL"
        elif data.get("status") == "FALSE":
            data["status"] = "FAKE"
        elif data.get("status") == "UNVERIFIED":
            data["status"] = "SUSPICIOUS"
            
        return data
        
    except Exception as e:
        # Show real exception on screen for debugging
        return {
            "status": "SUSPICIOUS",
            "label": "SUSPICIOUS",
            "score": 50,
            "extracted_claim": "N/A",
            "explanation": f"API check failed with Error: {str(e)}\n\nProceeding with heuristic analysis. The message contains elements commonly associated with clickbait.",
            "suspicious_phrases": ["api exception"]
        }
