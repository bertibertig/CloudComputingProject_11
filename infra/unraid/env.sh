# Sourced by deploy.sh and run-s4.sh: loads local.env next to this file.
# Variables already set in the environment take precedence.
_env_file="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/local.env"
if [[ -f "$_env_file" ]]; then
    while IFS='=' read -r _key _; do
        [[ "$_key" =~ ^[A-Z_][A-Z0-9_]*$ && -z "${!_key:-}" ]] || continue
        export "$_key=$(set -a; . "$_env_file"; printf '%s' "${!_key}")"
    done < "$_env_file"
fi
need() {
    local name
    for name in "$@"; do
        [[ -n "${!name:-}" ]] || { echo "set $name in infra/unraid/local.env (see local.env.example)" >&2; exit 2; }
    done
}
