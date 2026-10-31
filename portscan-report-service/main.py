import os
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pv import router as pv_router

app = FastAPI(title="PortScan Report Service")

# CORS setup for web builds
allowed_origins_env = os.getenv("ALLOWED_ORIGINS", "")
origins = [o.strip() for o in allowed_origins_env.split(",") if o.strip()]

app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_origins=origins if origins else ["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["Content-Disposition", "X-PV-Id", "X-PV-Pages"],
)

@app.get("/health")
def health():
    return {"status": "ok"}

app.include_router(pv_router)

if __name__ == "__main__":
    import uvicorn
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)
