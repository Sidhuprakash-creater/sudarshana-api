import streamlit as st
import json
import time
from dotenv import load_dotenv

from utils.classifier import MurilDetector
from utils.llm_manager import analyze_claim_with_llm
from utils.search import search_news

# Load environment variables
load_dotenv()

# Set page configurations
st.set_page_config(
    page_title="MisinfoGuard",
    page_icon="🛡️",
    layout="centered",
    initial_sidebar_state="expanded"
)

# Custom CSS for Mobile / WhatsApp feel
st.markdown("""
<style>
    .stApp {
        max-width: 800px;
        margin: 0 auto;
        font-family: "Segoe UI", "Helvetica Neue", Helvetica, Arial, sans-serif;
    }
    div[data-testid="stSidebar"] {
        background-color: #1F2C34;
        color: #FFFFFF;
    }
    .check-btn > button {
        background-color: #25D366 !important;
        color: black !important;
        font-weight: bold !important;
        width: 100%;
        border-radius: 8px;
        margin-top: 20px;
    }
    .result-container {
        padding: 20px;
        border-radius: 10px;
        margin-top: 20px;
        color: black;
        box-shadow: 0 4px 6px rgba(0,0,0,0.1);
    }
    .credibility-REAL { background-color: #d4edda; border: 2px solid #c3e6cb; }
    .credibility-MISINFORMATION { background-color: #f8d7da; border: 2px solid #f5c6cb; }
    .credibility-SUSPICIOUS { background-color: #fff3cd; border: 2px solid #ffeeba; }
    
    .label-text {
        font-size: 28px;
        font-weight: 800;
        text-align: center;
        margin-bottom: 15px;
    }
    .credibility-REAL .label-text { color: #155724; }
    .credibility-MISINFORMATION .label-text { color: #721c24; }
    .credibility-SUSPICIOUS .label-text { color: #856404; }
    
    .subtitle {
        color: #8bb3a8;
        font-size: 1.1em;
        margin-bottom: 1.5rem;
    }
</style>
""", unsafe_allow_html=True)

# Application Header
st.title("🛡️ MisinfoGuard")
st.markdown('<div class="subtitle">Odia • Hindi • Bengali WhatsApp Forward Fact Checker</div>', unsafe_allow_html=True)

# Use Session state to track inputs
if 'input_text' not in st.session_state:
    st.session_state.input_text = ""
if 'lang' not in st.session_state:
    st.session_state.lang = "Auto-detect"

# Load cache resources
@st.cache_resource
def load_classifier():
    return MurilDetector()

def load_sample_messages():
    try:
        with open("data/sample_messages.json", "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:
        return []

classifier = load_classifier()
samples = load_sample_messages()

# Sidebar: Samples & Settings
with st.sidebar:
    st.header("⚙️ Settings & Samples")
    st.markdown("Try with ready examples:")
    
    for sample in samples:
        if st.button(f"{sample['language']}: {sample['description']}", key=sample['id']):
            st.session_state.input_text = sample['text']
            st.rerun()
            
    st.markdown("---")
    st.markdown("ℹ️ **Tech Stack:** MuRIL, Groq (Llama-3), Tavily")

# Main Interface
st.markdown("### Paste a WhatsApp Message below:")
user_input = st.text_area("Message Text", value=st.session_state.input_text, height=150, placeholder="Paste forward here (supports Romanized Hinglish too)...")

# Detect Language (Mock for UI, could use langdetect in prod)
detected_lang_col, dummy_col = st.columns([1, 2])
with detected_lang_col:
    user_input_lower = user_input.lower()
    if "recharge" in user_input_lower or "ନିର୍ବାଚନ" in user_input:
        st.session_state.lang = "Odia"
    elif "यूनेस्को" in user_input or "जन गण मन" in user_input:
        st.session_state.lang = "Hindi"
    elif "ইসরো" in user_input:
        st.session_state.lang = "Bengali"
    elif "bhai" in user_input_lower or "kal se" in user_input_lower:
        st.session_state.lang = "Hinglish"
    elif user_input.strip() == "":
        st.session_state.lang = "Auto-detect"
    else:
        st.session_state.lang = "English"

# Only highlight language if detected
if st.session_state.lang != "Auto-detect":
    st.info(f"🌐 Detected Language: **{st.session_state.lang}**")

st.markdown('<div class="check-btn">', unsafe_allow_html=True)
check_btn = st.button("Check for Misinformation", use_container_width=True)
st.markdown('</div>', unsafe_allow_html=True)

if check_btn and user_input.strip():
    with st.spinner("Scanning with MuRIL + Fact-checking..."):
        # Step 1: MuRIL Classifier for Suspiciousness
        is_suspicious_muril, muril_score = classifier.is_suspicious(user_input)
        
        # Step 2: Live Web Search (Tavily)
        search_results = search_news(user_input)
        
        # Step 3: LLM Explanation & Verification (Groq)
        llm_response = analyze_claim_with_llm(user_input, search_results)
        
        # Display Results
        label = llm_response.get("label", "SUSPICIOUS").upper()
        # Fallback if invalid
        if label not in ["REAL", "MISINFORMATION", "SUSPICIOUS"]:
            label = "SUSPICIOUS"
            
        st.markdown(f'<div class="result-container credibility-{label}">', unsafe_allow_html=True)
        st.markdown(f'<div class="label-text">{label}</div>', unsafe_allow_html=True)
        
        # Metrics
        col1, col2 = st.columns(2)
        col1.metric("MuRIL Suspicion Score", f"{int(muril_score * 100)}%")
        col2.metric("Credibility Score", f"{llm_response.get('score', 0)}% Real")
        
        st.markdown('<hr style="border-top:1px solid #ccc;"/>', unsafe_allow_html=True)
        
        # Highlighting suspicious elements safely
        highlighted_input = user_input
        phrases = llm_response.get("suspicious_phrases", [])
        if isinstance(phrases, list):
            for phrase in phrases:
                if isinstance(phrase, str) and phrase and phrase.lower() in highlighted_input.lower() and len(phrase) > 3:
                    # Basic string replace for highlights
                    import re
                    try:
                        highlighted_input = re.sub(re.escape(phrase), f'<mark>{phrase}</mark>', highlighted_input, flags=re.IGNORECASE)
                    except:
                        pass
                    
        st.markdown("**Analyzed Message / Claim:**")
        st.markdown(f"*{highlighted_input}*", unsafe_allow_html=True)
        
        st.markdown("### 📝 Detailed Explanation")
        st.write(llm_response.get("explanation", "No detailed explanation available."))
        
        st.markdown("---")
        with st.expander("📚 Live Verified Sources"):
            if search_results:
                for res in search_results:
                    # Check if res is dict with 'url' and 'title', sometimes it might be fallback format
                    title = res.get('title', 'Source Link') if isinstance(res, dict) else "Source Link"
                    url = res.get('url', '#') if isinstance(res, dict) else "#"
                    st.markdown(f"- [{title}]({url})")
            else:
                st.write("No external sources matched.")
                
        st.markdown('</div>', unsafe_allow_html=True) # End of container
        
        # Bottom Buttons
        btn_col1, btn_col2, btn_col3 = st.columns(3)
        btn_col1.button("📋 Copy Explanation")
        btn_col2.button("📤 Share Result")
        if btn_col3.button("🔄 Check Another"):
            st.session_state.input_text = ""
            st.rerun()
            
st.markdown("<br><hr><center><small>Built with MuRIL + Gemini in Google Antigravity</small></center>", unsafe_allow_html=True)
