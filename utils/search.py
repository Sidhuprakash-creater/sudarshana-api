import os
from tavily import TavilyClient

def search_news(query):
    api_key = os.getenv("TAVILY_API_KEY")
    if not api_key:
        return [{"title": "API Key Missing", "url": "https://example.com", "content": "Tavily API key is missing. Add to .env for real-time fact checking."}]
        
    try:
        client = TavilyClient(api_key=api_key)
        query_truncated = query[:120] + "..." if len(query) > 120 else query
        response = client.search(
            query=f"{query_truncated} fact check India viral rumor",
            search_depth="basic",
            max_results=3
        )
        return response.get('results', [])
    except Exception as e:
        return [{"title": f"Search Error - {str(e)}", "url": "#", "content": "Failed to retrieve live news data."}]
