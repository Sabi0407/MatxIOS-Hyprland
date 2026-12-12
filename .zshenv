. "$HOME/.cargo/env"

# Agent SSH unique de la session (ssh-agent.socket utilisateur)
export SSH_AUTH_SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ssh-agent.socket"
