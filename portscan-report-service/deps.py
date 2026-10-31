import os
from functools import lru_cache

HERE = os.path.dirname(os.path.abspath(__file__))

def load_env_file(filepath: str):
    if not os.path.exists(filepath):
        return
    try:
        with open(filepath, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k = k.strip()
                v = v.strip().strip("'\"")
                if k and k not in os.environ:
                    os.environ[k] = v
    except Exception:
        pass

# Automatically load from local .env or parent .env.local if present
load_env_file(os.path.join(HERE, ".env"))
load_env_file(os.path.join(HERE, "..", ".env.local"))

def api_key() -> str:
    return os.environ.get("REPORT_SERVICE_API_KEY", "")

@lru_cache
def sb():
    from supabase import create_client
    url = os.environ.get("SUPABASE_URL", "")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY") or os.environ.get("SUPABASE_ANON_KEY", "")
    if not url or not key:
        raise RuntimeError("SUPABASE_URL ou clé Supabase (SUPABASE_SERVICE_ROLE_KEY ou SUPABASE_ANON_KEY) non configurée")
    return create_client(url, key)
