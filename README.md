# MisinfoGuard - Real-time Misinformation Flagger

MisinfoGuard is a tool for checking the credibility of regional language (Odia, Hindi, Bengali) WhatsApp forwards using NLP, cross-referencing against verified news sources.

## Features
- **Responsive UI:** WhatsApp-like feel in a Streamlit container.
- **Multilingual Support:** Odia, Hindi, Bengali, English, Hinglish.
- **NLP & Search Pipeline:** Utilizes MuRIL (or fallback multilingual embeddings), Groq (Llama-3.1-70B), and Tavily API.
- **Explainability:** Clear, highlighted reasoning for why a claim is categorized as real, misinformation, or suspicious.

## How to Run Locally

1. Create a virtual environment and install dependencies:
```bash
python -m venv venv
venv\Scripts\activate  # On Windows
pip install -r requirements.txt
```

2. Add your API keys to the `.env` file:
```env
GROQ_API_KEY="your_groq_api_key"
TAVILY_API_KEY="your_tavily_api_key"
```

3. Run the Streamlit app:
```bash
streamlit run app.py
```

## Deployment (Streamlit Community Cloud / Hugging Face Spaces)
- Create an account on Streamlit Community Cloud or HF Spaces.
- Add your GitHub repository.
- Ensure `requirements.txt` is in the root.
- Add `GROQ_API_KEY` and `TAVILY_API_KEY` as application secrets.
- Deploy!
