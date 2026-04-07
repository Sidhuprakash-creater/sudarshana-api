# 🛡️ MisinfoGuard: Complete Project Workflow

MisinfoGuard is an AI-powered verification system designed to protect regional language communities (Hindi, Odia, Bengali) from WhatsApp misinformation. This document outlines the end-to-end workflow, from user interaction to technical execution.

---

## 1. User Interaction Flow
1. **Input Selection**: 
   - User pastes a suspicious WhatsApp message into the text field.
   - User selects the preferred regional language for the explanation (Odia, Hindi, Bengali).
2. **Analysis**:
   - User clicks **"Verify Information"**.
   - The app displays a "Scanning with MuRIL..." state (our multilingual embedding model).
3. **Multi-Part Results**:
   - The app returns a clearly segmented result card:
     - **Verdict**: A bold status (REAL, FAKE, or SUSPICIOUS) translated into the target language.
     - **Extracted Claim**: A summary of the core claim the AI identified.
     - **Credibility Score**: A percentage-based confidence score.
     - **Detailed Explanation**: A step-by-step reasoning generated in the target regional language.
     - **Verified Sources**: A list of clickable URL links to fact-checking websites or news articles.
4. **Voice Feedback**:
   - User taps the **Speaker Icon** 🔊.
   - The AI reads out the explanation in a native-sounding voice using the local mobile TTS engine.
5. **Direct Verification**:
   - User taps on any source to open the news article directly in their browser for manual verification.

---

## 2. Technical Architecture Workflow
The system functions as a distributed pipeline:

```mermaid
graph TD
    A[Flutter App] -->|POST Request| B[FastAPI Backend]
    B -->|Language Tags| C[MuRIL Classifier]
    B -->|Search Query| D[Tavily Search API]
    D -->|Real-time News| B
    B -->|Context + Prompt| E[Groq AI Llama-3.1]
    E -->|JSON Response| B
    B -->|Multilingual JSON| A
    A -->|TTS Engines| F[Speaker Output]
```

- **Backend (Python)**:
  - **FastAPI**: Manages high-concurrency requests from mobile devices.
  - **MuRIL**: Identifies linguistic patterns associated with misinformation across Indian languages.
  - **Tavily**: Bypasses old training data by searching the LIVE internet for the latest news.
  - **Groq (Llama-3.1-8b)**: Processes the news results and generates human-like, translated explanations.

- **Frontend (Flutter)**:
  - **Public Tunnel**: Uses `localtunnel` to bridge the local PC server to the global internet, allowing any Android device to connect without complex firewall settings.
  - **State Management**: Handles real-time loading, language switching, and voice synthesis state.

---

## 3. Developer Execution Workflow (How to Run)

Follow these steps exactly to start the project for a demo:

### Phase A: Start the Backend
```bash
# 1. Activate Environment
.\venv\Scripts\activate

# 2. Start FastAPI Server
python -m uvicorn api:app --host 0.0.0.0 --port 8000
```

### Phase B: Open the Global Tunnel
This step is required for the mobile phone to talk to the PC:
```bash
# In a NEW terminal
npx localtunnel --port 8000 --subdomain misinfoguard-ps02-hackathon
```

### Phase C: Deploy the Mobile App
1. Ensure the `baseUrl` in `lib/services/api_service.dart` matches the tunnel URL (`https://misinfoguard-ps02-hackathon.loca.lt/api`).
2. Connect your Android device via USB.
3. Run the app:
```bash
cd frontend
flutter run
```

---

## 4. Key Features Implemented (Summary)
- [x] **Multilingual Support**: Prompts dynamically adjusted for regional languages.
- [x] **Bilingual Explanation**: Logic in English, output in Regional.
- [x] **Hybrid Verification**: LLM reasoning + Live Search data.
- [x] **Aural Accessibility**: Integrated Speaker output for non-literate or visually impaired users.
- [x] **Evidence-Focused**: Clickable links for source transparency.

---
> [!TIP]
> **Demo Hack**: Always select "Odia" or "Hindi" from the dropdown *before* clicking verify to show off the system's translation and regional voice capabilities!
