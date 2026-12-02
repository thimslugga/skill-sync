#!/bin/sh
set -eu

# skill-sync installer
# Usage: curl -fsSL https://raw.githubusercontent.com/thimslugga/skill-sync/main/scripts/install.sh | sh

REPO="thimslugga/skill-sync"
BINARY="skill-sync"

# Colors for terminal output
PURPLE='' CYAN='' GREEN='' RED='' YELLOW='' RESET=''
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    PURPLE='\033[38;2;225;53;255m'
    CYAN='\033[38;2;128;255;234m'
    GREEN='\033[38;2;80;250;123m'
    RED='\033[38;2;255;99;99m'
    YELLOW='\033[38;2;241;250;140m'
    RESET='\033[0m'
fi

info()  { printf '%b::%b %s\n' "${CYAN}" "${RESET}" "$1"; }
ok()    { printf '%b::%b %s\n' "${GREEN}" "${RESET}" "$1"; }
warn()  { printf '%b::%b %s\n' "${YELLOW}" "${RESET}" "$1"; }
error() { printf '%b::%b %s\n' "${RED}" "${RESET}" "$1" >&2; exit 1; }

# Choose install directory
choose_install_dir() {
    INSTALL_DIR=${INSTALL_DIR:-"${HOME}/.local/bin"}
    case "${INSTALL_DIR}" in
        /*) : ;;
        *) INSTALL_DIR=${PWD}/${INSTALL_DIR} ;;
    esac
    destination=${INSTALL_DIR}/${BINARY}
    [ ! -d "${destination}" ] || error "Destination is a directory: ${destination}"
    mkdir -p "${INSTALL_DIR}"
}

# Get the script from this checkout or download it from GitHub
get_script() {
    case "${0##*/}" in
        install.sh)
            checkout_script=$(dirname "$0")/../skill_sync.py
            if [ -f "${checkout_script}" ]; then
                info "Copying skill_sync.py from the checkout..."
                cp "${checkout_script}" "${candidate}"
                return
            fi
            ;;
        *) : ;;
    esac
    info "Downloading skill_sync.py from ${REPO} (main)..."
    url="https://raw.githubusercontent.com/${REPO}/main/skill_sync.py"
    curl -fsSL "${url}" -o "${candidate}" || error "Could not download ${url}"
}

# Install the CLI
install() {
    work_dir=$(mktemp -d "${INSTALL_DIR}/.skill-sync-install.XXXXXXXX")
    trap 'rm -rf "${work_dir:?}"' 0
    trap 'exit 1' HUP INT TERM
    candidate=${work_dir}/${BINARY}
    get_script

    IFS= read -r shebang < "${candidate}" || error "The script is empty or incomplete."
    [ "${shebang}" = '#!/usr/bin/env -S uv run --script' ] || error "Unexpected skill-sync script header."
    if ! command -v uv >/dev/null 2>&1; then
        python3 -c 'import sys; sys.exit(sys.version_info < (3, 12))' 2>/dev/null ||
            error "Install uv or Python 3.12 or later, then run the installer again."
        sed '1s|.*|#!/usr/bin/env python3|' "${candidate}" > "${work_dir}/python-script"
        mv "${work_dir}/python-script" "${candidate}"
    fi

    info "Installing to ${destination}..."
    chmod 755 "${candidate}"
    "${candidate}" --help >/dev/null || error "The skill-sync CLI could not start."
    mv -f "${candidate}" "${destination}"
}

# Verify installation
verify() {
    ok "Installed ${BINARY}"
    if [ "$(command -v "${BINARY}" || :)" != "${destination}" ]; then
        warn "Your shell won't find this copy of ${BINARY} first on PATH."
        warn "Add this to your shell profile:"
        quoted_dir=$(printf '%s\n' "${INSTALL_DIR}" | sed "s/'/'\\\\''/g")
        printf "  export PATH='%s':\"\$PATH\"\n" "${quoted_dir}"
    fi
}

# Main
main() {
    case "${1:-}" in
        -h | --help)
            printf '%s\n' 'Usage: sh scripts/install.sh' \
                'Set INSTALL_DIR to change the destination (default: ~/.local/bin).'
            return
            ;;
        *) [ "$#" -eq 0 ] || error "Unknown argument: $1 (use --help)" ;;
    esac

    printf '\n%b  skill-sync installer%b\n\n' "${PURPLE}" "${RESET}"

    choose_install_dir
    install
    verify

    printf '\n%b  Get started:%b\n' "${CYAN}" "${RESET}"
    printf '%s\n' \
        '    skill-sync --help      # Show commands and options' \
        '    skill-sync -n sync     # Preview changes after configuring your source' \
        '    skill-sync sync        # Apply the changes'
    printf '\n'
}

main "$@"
