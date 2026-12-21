#!/bin/sh
set -e

PORT="${PORT:-8000}"
echo "=== Energy Intelligence Platform | PORT=$PORT ==="

# ── 0. Create all database tables safely via SQLAlchemy ───────────────────
echo "Creating/verifying database tables..."
python -c "
from app.core.database import engine, Base
import app.models
Base.metadata.create_all(bind=engine)
print('Tables created successfully ✓')
"
alembic stamp head 2>/dev/null || true

# ── 1. Start uvicorn immediately in background ───────────────────────────
uvicorn app.main:app --host 0.0.0.0 --port "$PORT" --workers 1 --no-access-log &
UVICORN_PID=$!
echo "uvicorn started (PID=$UVICORN_PID)"

# ── 2. Wait until /health responds (max 60s) ─────────────────────────────
echo "Waiting for uvicorn to be ready..."
TRIES=0
until curl -sf "http://localhost:$PORT/health" > /dev/null 2>&1; do
    TRIES=$((TRIES+1))
    [ $TRIES -ge 30 ] && echo "uvicorn did not respond — check DATABASE_URL" && kill $UVICORN_PID && exit 1
    sleep 2
done
echo "Server ready ✓  (/health responding)"

# ── 3. Seed Admin User & Master Data (No fake 3-day history) ─────────────
(
    sleep 2
    echo "[seed] Running master seed..."
    python -m app.seed.run_seed 2>&1 || true
    echo "[seed] Complete ✓"
) &

# ── 4. Keep the container alive ──────────────────────────────────────────
echo "=== App live and ready for Telegraf! ==="
wait $UVICORN_PID
