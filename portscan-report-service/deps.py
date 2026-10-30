import os
from functools import lru_cache

def api_key() -> str:
    return os.environ.get("REPORT_SERVICE_API_KEY", "")

@lru_cache
def sb():
    from supabase import create_client
    url = os.environ.get("SUPABASE_URL", "")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")
    if not url or not key:
        raise RuntimeError("SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY is not configured")
    return create_client(url, key)
