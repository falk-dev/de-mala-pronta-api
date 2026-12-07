#!/usr/bin/env bash

set -euo pipefail

PAUSAR=false
VELOCIDADE_LENTA=500
MODO_LENTO=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pausar|-p)
      PAUSAR=true
      ;;
    --lento|-l)
      MODO_LENTO=true
      if [[ $# -gt 1 && "$2" =~ ^[0-9]+$ ]]; then
        VELOCIDADE_LENTA="$2"
        shift
      fi
      ;;
    --ajuda|-h)
      cat <<'EOF'
Uso: ./apresentar.sh [opções]

Opções:
  -p, --pausar  aguarda Enter antes de cada cenário
  -l, --lento [ms]
                aumenta o atraso das ações no navegador (padrão: 500 ms)
  -h, --ajuda   mostra esta mensagem

A apresentação inicia o servidor em http://localhost:8080 e executa os
cenários WEB-01 a WEB-08. O banco de dados não é apagado automaticamente.
EOF
      exit 0
      ;;
    *)
      echo "Opção desconhecida: $1" >&2
      exit 1
      ;;
  esac
  shift
done

cd "$(dirname "$0")"

if [[ "$MODO_LENTO" == true ]]; then
  export PLAYWRIGHT_SLOW_MO="$VELOCIDADE_LENTA"
else
  export PLAYWRIGHT_SLOW_MO=80
fi

if ! command -v go >/dev/null 2>&1; then
  echo "Go não encontrado." >&2
  exit 1
fi

if [[ ! -d node_modules/playwright ]]; then
  echo "Dependências do navegador não encontradas." >&2
  echo "Execute: npm ci && npx playwright install chromium" >&2
  exit 1
fi

if curl --silent --max-time 1 http://localhost:8080/ >/dev/null; then
  echo "A porta 8080 já está em uso. Encerre o servidor anterior antes de iniciar a apresentação." >&2
  exit 1
fi

PASTA_TEMP=$(mktemp -d "${TMPDIR:-/tmp}/de-mala-pronta.XXXXXX")
LOG_SERVIDOR="$PASTA_TEMP/servidor.log"
EXECUTAVEL="$PASTA_TEMP/servidor"
GO_PID=""

encerrar_servidor() {
  if [[ -n "$GO_PID" ]] && kill -0 "$GO_PID" 2>/dev/null; then
    kill "$GO_PID" 2>/dev/null || true
    wait "$GO_PID" 2>/dev/null || true
  fi
  rm -f "$LOG_SERVIDOR" "$EXECUTAVEL"
  rmdir "$PASTA_TEMP"
}

trap encerrar_servidor EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo
echo "================================================="
echo " APRESENTAÇÃO — DE MALA PRONTA"
echo "================================================="
echo
echo "Arquitetura: HTML + JavaScript -> API Go -> SQLite"
echo "Camadas: Controlador -> Serviço -> DAO -> Banco"
echo

go build -o "$EXECUTAVEL" main.go
"$EXECUTAVEL" >"$LOG_SERVIDOR" 2>&1 &
GO_PID=$!

servidor_disponivel() {
  grep -Fq 'Servidor em http://localhost:8080' "$LOG_SERVIDOR" &&
    curl --fail --silent --max-time 1 http://localhost:8080/ >/dev/null
}

for _ in $(seq 1 30); do
  if ! kill -0 "$GO_PID" 2>/dev/null; then
    cat "$LOG_SERVIDOR" >&2
    exit 1
  fi
  if servidor_disponivel; then
    break
  fi
  sleep 1
done

if ! servidor_disponivel; then
  cat "$LOG_SERVIDOR" >&2
  echo "O servidor não ficou disponível em http://localhost:8080." >&2
  exit 1
fi

echo "Servidor disponível em http://localhost:8080"

pausar() {
  if [[ "$PAUSAR" == true ]]; then
    echo
    read -r -p "Pressione Enter para continuar..."
  fi
}

cenario() {
  local numero="$1"
  local titulo="$2"

  echo
  echo "-------------------------------------------------"
  echo "$numero — $titulo"
  echo "-------------------------------------------------"
  pausar
  if ! node "tests/testcase-studio/${numero}.spec.js"; then
    cat "$LOG_SERVIDOR" >&2
    exit 1
  fi
  pausar
}

cenario WEB-01 "Cadastrar uma viagem"
cenario WEB-02 "Validar viagem sem título"
cenario WEB-03 "Editar a primeira viagem"
cenario WEB-04 "Cadastrar destino relacionado"
cenario WEB-05 "Cadastrar despesa relacionada"
cenario WEB-06 "Validar despesa com valor zero"
cenario WEB-07 "Consultar total de despesas"
cenario WEB-08 "Excluir despesa"

echo
echo "================================================="
echo " APRESENTAÇÃO CONCLUÍDA"
echo "================================================="
