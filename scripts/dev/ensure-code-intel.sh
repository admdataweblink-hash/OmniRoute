#!/usr/bin/env bash
# SessionStart hook: garante Graphify, CodeGraph e claude-mem disponíveis e atualizados.
# Idempotente e nunca derruba a sessão (sempre exit 0).
# Uso: ensure-code-intel.sh [--codegraph]   (--codegraph só em repositórios com código-fonte)
set -u
ROOT="${CLAUDE_PROJECT_DIR:-$(pwd)}"
WANT_CODEGRAPH=0; [ "${1:-}" = "--codegraph" ] && WANT_CODEGRAPH=1
export PATH="$HOME/.local/bin:$PATH"
say() { echo "[code-intel] $*" >&2; }
cd "$ROOT" || exit 0

# 1) Graphify (PyPI: graphifyy) — grafo de conhecimento (código + docs)
if ! command -v graphify >/dev/null 2>&1; then
  say "instalando graphify..."
  pip install -q --user --break-system-packages graphifyy >/dev/null 2>&1 \
    || pip install -q graphifyy >/dev/null 2>&1 || say "falha ao instalar graphify"
  export PATH="$(python3 -m site --user-base 2>/dev/null)/bin:$PATH"
fi
if command -v graphify >/dev/null 2>&1; then
  graphify install --platform claude >/dev/null 2>&1 || true   # skill /graphify
  # AST-only, sem custo de API; em segundo plano para não bloquear a sessão (repos grandes)
  nohup graphify update . >"${TMPDIR:-/tmp}/graphify-update.log" 2>&1 &
fi

# 2) CodeGraph — índice de símbolos + servidor MCP (só repos com código)
if [ "$WANT_CODEGRAPH" = 1 ]; then
  if ! command -v codegraph >/dev/null 2>&1; then
    say "instalando codegraph..."
    npm i -g @colbymchenry/codegraph >/dev/null 2>&1 || say "falha ao instalar codegraph"
  fi
  if command -v codegraph >/dev/null 2>&1; then
    codegraph telemetry off >/dev/null 2>&1 || true
    # indexação em segundo plano (primeira vez pode levar minutos em repos grandes)
    if [ -d .codegraph ]; then nohup codegraph sync >"${TMPDIR:-/tmp}/codegraph.log" 2>&1 &
    else nohup codegraph init -y >"${TMPDIR:-/tmp}/codegraph.log" 2>&1 & fi
  fi
fi

# 3) claude-mem — memória persistente entre sessões (provider local, sem conta, sem telemetria)
if [ ! -x "$HOME/.local/bin/claude-mem" ]; then
  say "instalando claude-mem..."
  npx -y claude-mem install --provider claude --no-auto-start --ide claude-code >/dev/null 2>&1 \
    || say "falha ao instalar claude-mem"
  npx -y claude-mem telemetry disable >/dev/null 2>&1 || true
fi
exit 0
