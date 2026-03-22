#!/usr/bin/env python3
"""
Local memory database for Claude Agent.
SQLite + sqlite-vec for semantic vector search.
All data stays on this machine.
"""

import sqlite3
import sqlite_vec
import json
import sys
import os
import struct
from datetime import datetime, date
from pathlib import Path

DB_PATH = Path(__file__).parent / "memory.db"

# --- Embedding Configuration ---
# Voyage 3: best quality, $0.06/M tokens (~$0.003/month for personal use)
# MiniLM: free, local, offline, good enough for basic matching
VOYAGE_API_KEY = os.environ.get("VOYAGE_API_KEY", "")
USE_VOYAGE = bool(VOYAGE_API_KEY)

# Dimensions must match the model
VOYAGE_DIM = 1024
LOCAL_DIM = 384
EMBEDDING_DIM = VOYAGE_DIM if USE_VOYAGE else LOCAL_DIM

LOCAL_MODEL_NAME = "all-MiniLM-L6-v2"
_local_model = None
_voyage_client = None


def get_local_model():
    global _local_model
    if _local_model is None:
        from sentence_transformers import SentenceTransformer
        _local_model = SentenceTransformer(LOCAL_MODEL_NAME)
    return _local_model


def get_voyage_client():
    global _voyage_client
    if _voyage_client is None:
        import voyageai
        _voyage_client = voyageai.Client(api_key=VOYAGE_API_KEY)
    return _voyage_client


def embed_text(text: str) -> bytes:
    """Generate embedding using Voyage 3 (if key set) or local MiniLM."""
    if USE_VOYAGE:
        client = get_voyage_client()
        result = client.embed([text], model="voyage-3", input_type="document")
        vec = result.embeddings[0]
        return struct.pack(f"{VOYAGE_DIM}f", *vec)
    else:
        model = get_local_model()
        vec = model.encode(text, normalize_embeddings=True)
        return struct.pack(f"{LOCAL_DIM}f", *vec.tolist())


def embed_query(text: str) -> bytes:
    """Generate embedding for a search query (Voyage distinguishes query vs document)."""
    if USE_VOYAGE:
        client = get_voyage_client()
        result = client.embed([text], model="voyage-3", input_type="query")
        vec = result.embeddings[0]
        return struct.pack(f"{VOYAGE_DIM}f", *vec)
    else:
        model = get_local_model()
        vec = model.encode(text, normalize_embeddings=True)
        return struct.pack(f"{LOCAL_DIM}f", *vec.tolist())


def get_db() -> sqlite3.Connection:
    """Get database connection with sqlite-vec loaded."""
    db = sqlite3.connect(str(DB_PATH))
    db.enable_load_extension(True)
    sqlite_vec.load(db)
    db.enable_load_extension(False)
    db.row_factory = sqlite3.Row
    return db


def init_db():
    """Create tables if they don't exist."""
    db = get_db()

    db.executescript("""
        CREATE TABLE IF NOT EXISTS memories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            content TEXT NOT NULL,
            category TEXT NOT NULL DEFAULT 'fact',
            source TEXT DEFAULT 'conversation',
            created_at TEXT NOT NULL DEFAULT (datetime('now', 'localtime')),
            date_ref TEXT,
            metadata TEXT DEFAULT '{}'
        );

        CREATE TABLE IF NOT EXISTS relationships (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL UNIQUE,
            context TEXT,
            relationship TEXT,
            first_mentioned TEXT NOT NULL DEFAULT (date('now', 'localtime')),
            last_mentioned TEXT NOT NULL DEFAULT (date('now', 'localtime')),
            notes TEXT DEFAULT '',
            metadata TEXT DEFAULT '{}'
        );

        CREATE TABLE IF NOT EXISTS patterns (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            category TEXT NOT NULL,
            pattern TEXT NOT NULL,
            confidence REAL DEFAULT 0.5,
            evidence_count INTEGER DEFAULT 1,
            first_observed TEXT NOT NULL DEFAULT (date('now', 'localtime')),
            last_observed TEXT NOT NULL DEFAULT (date('now', 'localtime')),
            metadata TEXT DEFAULT '{}'
        );

        CREATE TABLE IF NOT EXISTS conversations (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            direction TEXT NOT NULL CHECK (direction IN ('IN', 'OUT')),
            user_name TEXT NOT NULL,
            message TEXT NOT NULL,
            channel TEXT DEFAULT 'telegram',
            created_at TEXT NOT NULL DEFAULT (datetime('now', 'localtime'))
        );
    """)

    # Create virtual table for vector search
    try:
        db.execute(f"""
            CREATE VIRTUAL TABLE IF NOT EXISTS memory_vectors USING vec0(
                memory_id INTEGER PRIMARY KEY,
                embedding float[{EMBEDDING_DIM}]
            );
        """)
    except Exception:
        pass  # Already exists

    db.commit()
    db.close()


def store_memory(content: str, category: str = "fact", source: str = "conversation", metadata: dict = None) -> int:
    """Store a memory with its embedding for semantic search."""
    db = get_db()

    cursor = db.execute(
        "INSERT INTO memories (content, category, source, date_ref, metadata) VALUES (?, ?, ?, ?, ?)",
        (content, category, source, date.today().isoformat(), json.dumps(metadata or {}))
    )
    memory_id = cursor.lastrowid

    # Generate and store embedding
    embedding = embed_text(content)
    db.execute(
        "INSERT INTO memory_vectors (memory_id, embedding) VALUES (?, ?)",
        (memory_id, embedding)
    )

    db.commit()
    db.close()
    return memory_id


def search_memories(query: str, limit: int = 10, category: str = None) -> list[dict]:
    """Semantic search across memories. Returns most relevant memories."""
    db = get_db()
    query_embedding = embed_query(query)

    if category:
        results = db.execute("""
            SELECT m.id, m.content, m.category, m.source, m.created_at, m.date_ref,
                   v.distance
            FROM memory_vectors v
            JOIN memories m ON m.id = v.memory_id
            WHERE m.category = ?
            ORDER BY v.distance
            LIMIT ?
        """, (category, limit)).fetchall()
    else:
        results = db.execute(f"""
            SELECT m.id, m.content, m.category, m.source, m.created_at, m.date_ref,
                   v.distance
            FROM (
                SELECT memory_id, distance
                FROM memory_vectors
                WHERE embedding MATCH ?
                ORDER BY distance
                LIMIT ?
            ) v
            JOIN memories m ON m.id = v.memory_id
        """, (query_embedding, limit)).fetchall()

    db.close()
    return [dict(r) for r in results]


def get_recent_memories(limit: int = 30) -> list[dict]:
    """Get most recent memories (for context loading)."""
    db = get_db()
    results = db.execute(
        "SELECT id, content, category, source, created_at, date_ref FROM memories ORDER BY created_at DESC LIMIT ?",
        (limit,)
    ).fetchall()
    db.close()
    return [dict(r) for r in results]


def store_relationship(name: str, context: str = "", relationship: str = "", notes: str = "") -> int:
    """Store or update a person/relationship."""
    db = get_db()

    existing = db.execute("SELECT id FROM relationships WHERE name = ?", (name,)).fetchone()

    if existing:
        db.execute("""
            UPDATE relationships
            SET context = CASE WHEN ? != '' THEN ? ELSE context END,
                relationship = CASE WHEN ? != '' THEN ? ELSE relationship END,
                notes = CASE WHEN ? != '' THEN notes || '\n' || ? ELSE notes END,
                last_mentioned = date('now', 'localtime')
            WHERE name = ?
        """, (context, context, relationship, relationship, notes, notes, name))
        rid = existing["id"]
    else:
        cursor = db.execute(
            "INSERT INTO relationships (name, context, relationship, notes) VALUES (?, ?, ?, ?)",
            (name, context, relationship, notes)
        )
        rid = cursor.lastrowid

    db.commit()
    db.close()
    return rid


def get_relationships() -> list[dict]:
    """Get all relationships."""
    db = get_db()
    results = db.execute("SELECT * FROM relationships ORDER BY last_mentioned DESC").fetchall()
    db.close()
    return [dict(r) for r in results]


def store_pattern(category: str, pattern: str) -> int:
    """Store or reinforce a behavioral pattern."""
    db = get_db()

    existing = db.execute(
        "SELECT id, evidence_count FROM patterns WHERE category = ? AND pattern = ?",
        (category, pattern)
    ).fetchone()

    if existing:
        db.execute("""
            UPDATE patterns
            SET evidence_count = evidence_count + 1,
                confidence = MIN(1.0, confidence + 0.1),
                last_observed = date('now', 'localtime')
            WHERE id = ?
        """, (existing["id"],))
        pid = existing["id"]
    else:
        cursor = db.execute(
            "INSERT INTO patterns (category, pattern) VALUES (?, ?)",
            (category, pattern)
        )
        pid = cursor.lastrowid

    db.commit()
    db.close()
    return pid


def reindex_all():
    """Re-embed all memories. Run after switching embedding models."""
    db = get_db()
    # Drop and recreate vector table with correct dimensions
    try:
        db.execute("DROP TABLE IF EXISTS memory_vectors")
        db.execute(f"""
            CREATE VIRTUAL TABLE memory_vectors USING vec0(
                memory_id INTEGER PRIMARY KEY,
                embedding float[{EMBEDDING_DIM}]
            );
        """)
    except Exception as e:
        print(f"Error recreating vector table: {e}")
        return

    memories = db.execute("SELECT id, content FROM memories").fetchall()
    total = len(memories)
    print(f"Re-embedding {total} memories with {'Voyage 3' if USE_VOYAGE else 'MiniLM'} ({EMBEDDING_DIM}d)...")

    if USE_VOYAGE:
        # Batch embed to minimize API calls (Voyage supports batches)
        import time
        batch_size = 8
        for batch_start in range(0, total, batch_size):
            batch = memories[batch_start:batch_start + batch_size]
            texts = [row["content"] for row in batch]
            try:
                client = get_voyage_client()
                result = client.embed(texts, model="voyage-3", input_type="document")
                for j, row in enumerate(batch):
                    vec_bytes = struct.pack(f"{VOYAGE_DIM}f", *result.embeddings[j])
                    db.execute(
                        "INSERT INTO memory_vectors (memory_id, embedding) VALUES (?, ?)",
                        (row["id"], vec_bytes)
                    )
                print(f"  {min(batch_start + batch_size, total)}/{total}")
            except Exception as e:
                if "RateLimit" in str(type(e).__name__) or "rate" in str(e).lower():
                    print(f"  Rate limited, waiting 25s...")
                    time.sleep(25)
                    # Retry this batch
                    client = get_voyage_client()
                    result = client.embed(texts, model="voyage-3", input_type="document")
                    for j, row in enumerate(batch):
                        vec_bytes = struct.pack(f"{VOYAGE_DIM}f", *result.embeddings[j])
                        db.execute(
                            "INSERT INTO memory_vectors (memory_id, embedding) VALUES (?, ?)",
                            (row["id"], vec_bytes)
                        )
                    print(f"  {min(batch_start + batch_size, total)}/{total}")
                else:
                    raise
            if batch_start + batch_size < total:
                time.sleep(1)  # Small delay between batches
    else:
        for i, row in enumerate(memories):
            embedding = embed_text(row["content"])
            db.execute(
                "INSERT INTO memory_vectors (memory_id, embedding) VALUES (?, ?)",
                (row["id"], embedding)
            )
            if (i + 1) % 10 == 0 or i + 1 == total:
                print(f"  {i + 1}/{total}")

    db.commit()
    db.close()
    print("Done.")


def get_patterns() -> list[dict]:
    """Get all patterns sorted by confidence."""
    db = get_db()
    results = db.execute(
        "SELECT * FROM patterns ORDER BY confidence DESC, evidence_count DESC"
    ).fetchall()
    db.close()
    return [dict(r) for r in results]


def log_conversation(direction: str, user_name: str, message: str, channel: str = "telegram"):
    """Log a conversation message."""
    db = get_db()
    db.execute(
        "INSERT INTO conversations (direction, user_name, message, channel) VALUES (?, ?, ?, ?)",
        (direction, user_name, message, channel)
    )
    db.commit()
    db.close()


def get_conversations(limit: int = 50, channel: str = None) -> list[dict]:
    """Get recent conversations."""
    db = get_db()
    if channel:
        results = db.execute(
            "SELECT * FROM conversations WHERE channel = ? ORDER BY created_at DESC LIMIT ?",
            (channel, limit)
        ).fetchall()
    else:
        results = db.execute(
            "SELECT * FROM conversations ORDER BY created_at DESC LIMIT ?",
            (limit,)
        ).fetchall()
    db.close()
    return [dict(r) for r in reversed(results)]


def get_stats() -> dict:
    """Get memory system statistics."""
    db = get_db()
    stats = {
        "total_memories": db.execute("SELECT COUNT(*) FROM memories").fetchone()[0],
        "total_relationships": db.execute("SELECT COUNT(*) FROM relationships").fetchone()[0],
        "total_patterns": db.execute("SELECT COUNT(*) FROM patterns").fetchone()[0],
        "total_conversations": db.execute("SELECT COUNT(*) FROM conversations").fetchone()[0],
        "categories": {},
        "db_size_kb": round(os.path.getsize(str(DB_PATH)) / 1024, 1) if DB_PATH.exists() else 0,
    }

    for row in db.execute("SELECT category, COUNT(*) as count FROM memories GROUP BY category"):
        stats["categories"][row["category"]] = row["count"]

    db.close()
    return stats


def sync_to_markdown(vault_path: str):
    """Sync database contents to markdown files (cache layer)."""
    vault = Path(vault_path)

    # Sync memories.md
    memories = get_recent_memories(100)
    by_date = {}
    for m in memories:
        d = m["date_ref"] or m["created_at"][:10]
        if d not in by_date:
            by_date[d] = []
        by_date[d].append(m)

    lines = ["# Memories\n", "<!-- Auto-synced from memory.db. Edit the database, not this file. -->\n"]
    for d in sorted(by_date.keys(), reverse=True):
        lines.append(f"\n## {d}")
        for m in by_date[d]:
            lines.append(f"- [{m['category']}] {m['content']}")

    (vault / "_context/memories.md").write_text("\n".join(lines) + "\n")

    # Sync relationships.md
    rels = get_relationships()
    lines = ["# Relationships\n", "<!-- Auto-synced from memory.db. -->\n"]
    for r in rels:
        lines.append(f"\n## {r['name']}")
        lines.append(f"- First mentioned: {r['first_mentioned']}")
        if r["context"]:
            lines.append(f"- Context: {r['context']}")
        if r["relationship"]:
            lines.append(f"- Relationship: {r['relationship']}")
        if r["notes"]:
            lines.append(f"- Notes: {r['notes']}")

    (vault / "_context/relationships.md").write_text("\n".join(lines) + "\n")

    # Sync patterns.md
    pats = get_patterns()
    by_cat = {}
    for p in pats:
        if p["category"] not in by_cat:
            by_cat[p["category"]] = []
        by_cat[p["category"]].append(p)

    lines = ["# Patterns\n", "<!-- Auto-synced from memory.db. -->\n"]
    for cat in sorted(by_cat.keys()):
        lines.append(f"\n## {cat}")
        for p in by_cat[cat]:
            conf = f" ({int(p['confidence']*100)}%)" if p["evidence_count"] > 1 else ""
            lines.append(f"- {p['pattern']}{conf}")

    (vault / "_context/patterns.md").write_text("\n".join(lines) + "\n")


# --- CLI Interface ---

def main():
    """CLI for the memory system. Used by the agent via Bash."""
    if len(sys.argv) < 2:
        print("Usage: memory_db.py <command> [args]")
        print("Commands: init, store, search, recent, relationship, pattern, conversations, stats, sync, reindex, info")
        sys.exit(1)

    cmd = sys.argv[1]

    if cmd == "init":
        init_db()
        print("Database initialized at", DB_PATH)

    elif cmd == "store":
        # memory_db.py store "content" [category] [source]
        content = sys.argv[2] if len(sys.argv) > 2 else ""
        category = sys.argv[3] if len(sys.argv) > 3 else "fact"
        source = sys.argv[4] if len(sys.argv) > 4 else "conversation"
        if not content:
            print("Error: content required")
            sys.exit(1)
        mid = store_memory(content, category, source)
        print(json.dumps({"id": mid, "status": "stored"}))

    elif cmd == "search":
        # memory_db.py search "query" [limit] [category]
        query = sys.argv[2] if len(sys.argv) > 2 else ""
        limit = int(sys.argv[3]) if len(sys.argv) > 3 else 10
        category = sys.argv[4] if len(sys.argv) > 4 else None
        if not query:
            print("Error: query required")
            sys.exit(1)
        results = search_memories(query, limit, category)
        print(json.dumps(results, indent=2))

    elif cmd == "recent":
        limit = int(sys.argv[2]) if len(sys.argv) > 2 else 30
        results = get_recent_memories(limit)
        print(json.dumps(results, indent=2))

    elif cmd == "relationship":
        # memory_db.py relationship "name" "context" "relationship" "notes"
        name = sys.argv[2] if len(sys.argv) > 2 else ""
        context = sys.argv[3] if len(sys.argv) > 3 else ""
        relationship = sys.argv[4] if len(sys.argv) > 4 else ""
        notes = sys.argv[5] if len(sys.argv) > 5 else ""
        if not name:
            print("Error: name required")
            sys.exit(1)
        rid = store_relationship(name, context, relationship, notes)
        print(json.dumps({"id": rid, "status": "stored"}))

    elif cmd == "pattern":
        # memory_db.py pattern "category" "pattern"
        category = sys.argv[2] if len(sys.argv) > 2 else ""
        pattern = sys.argv[3] if len(sys.argv) > 3 else ""
        if not category or not pattern:
            print("Error: category and pattern required")
            sys.exit(1)
        pid = store_pattern(category, pattern)
        print(json.dumps({"id": pid, "status": "stored"}))

    elif cmd == "log":
        # memory_db.py log "IN|OUT" "user" "message"
        direction = sys.argv[2] if len(sys.argv) > 2 else ""
        user = sys.argv[3] if len(sys.argv) > 3 else ""
        message = sys.argv[4] if len(sys.argv) > 4 else ""
        if not all([direction, user, message]):
            print("Error: direction, user, and message required")
            sys.exit(1)
        log_conversation(direction, user, message)
        print(json.dumps({"status": "logged"}))

    elif cmd == "conversations":
        limit = int(sys.argv[2]) if len(sys.argv) > 2 else 50
        results = get_conversations(limit)
        print(json.dumps(results, indent=2))

    elif cmd == "stats":
        print(json.dumps(get_stats(), indent=2))

    elif cmd == "sync":
        vault_path = sys.argv[2] if len(sys.argv) > 2 else os.environ.get("VAULT_PATH", "/Users/kholegwebu/Claude-Agent")
        sync_to_markdown(vault_path)
        print("Synced to markdown files")

    elif cmd == "reindex":
        reindex_all()

    elif cmd == "info":
        print(json.dumps({
            "model": "voyage-3" if USE_VOYAGE else LOCAL_MODEL_NAME,
            "dimensions": EMBEDDING_DIM,
            "voyage_key_set": USE_VOYAGE,
            "db_path": str(DB_PATH),
            "db_exists": DB_PATH.exists(),
        }, indent=2))

    else:
        print(f"Unknown command: {cmd}")
        sys.exit(1)


if __name__ == "__main__":
    main()
