#!/usr/bin/env bash
set -euo pipefail

readonly NEMO_DESKTOP_FILE="nemo.desktop"
readonly NEMO_MIME_TYPE="inode/directory"
readonly KNOWN_FILE_MANAGERS=(nemo nautilus caja pcmanfm pcmanfm-qt thunar dolphin files "org.gnome.Nautilus" "org.gnome.Nemo")
readonly KNOWN_FILE_MANAGER_DESKTOP_IDS=(nautilus.desktop org.gnome.Nautilus.desktop caja.desktop org.gnome.Nemo.desktop pcmanfm.desktop pcmanfm-qt.desktop thunar.desktop org.kde.dolphin.desktop nemo.desktop)

XFCE_HELPERS_TMP=""

cleanup() {
    if [[ -n "${XFCE_HELPERS_TMP}" && -f "${XFCE_HELPERS_TMP}" ]]; then
        rm -f "${XFCE_HELPERS_TMP}"
    fi
}
trap cleanup EXIT

log() {
    printf '%s\n' "$*"
}

err() {
    printf 'Error: %s\n' "$*" >&2
}

require_command() {
    local cmd="$1"
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        err "required command '${cmd}' not found"
        exit 1
    fi
}

detect_package_manager() {
    if command -v rpm-ostree >/dev/null 2>&1; then
        printf 'rpm-ostree\n'
    elif command -v apt-get >/dev/null 2>&1; then
        printf 'apt\n'
    elif command -v dnf >/dev/null 2>&1; then
        printf 'dnf\n'
    elif command -v pacman >/dev/null 2>&1; then
        printf 'pacman\n'
    elif command -v zypper >/dev/null 2>&1; then
        printf 'zypper\n'
    else
        printf 'none\n'
    fi
}

install_nemo() {
    local pkg_manager="$1"

    case "${pkg_manager}" in
        rpm-ostree)
            sudo rpm-ostree install -y nemo
            ;;
        apt)
            sudo apt-get install -y nemo
            ;;
        dnf)
            sudo dnf install -y nemo
            ;;
        pacman)
            sudo pacman -S --needed --noconfirm nemo
            ;;
        zypper)
            sudo zypper install -y nemo
            ;;
        *)
            err "unsupported package manager '${pkg_manager}'"
            exit 1
            ;;
    esac
}

is_xfce_desktop() {
    local desktop_env="${XDG_CURRENT_DESKTOP:-}${DESKTOP_SESSION:-}"
    [[ "${desktop_env,,}" == *xfce* ]]
}

is_gsettings_desktop() {
    local desktop_env="${XDG_CURRENT_DESKTOP:-}${DESKTOP_SESSION:-}"
    [[ "${desktop_env,,}" =~ (gnome|cinnamon|mate|unity|budgie) ]]
}

is_kde_desktop() {
    local desktop_env="${XDG_CURRENT_DESKTOP:-}${DESKTOP_SESSION:-}"
    [[ "${desktop_env,,}" == *kde* ]]
}

xfce_config_present() {
    [[ -d "${HOME}/.config/xfce4" ]]
}

value_is_known_file_manager() {
    local value="$1"
    local fm

    if [[ -z "${value}" ]]; then
        return 0
    fi

    for fm in "${KNOWN_FILE_MANAGERS[@]}"; do
        if [[ "${value}" == "${fm}" || "${value}" == "${fm}".* ]]; then
            return 0
        fi
    done

    return 1
}

is_known_file_manager_desktop_id() {
    local value="$1"
    local fm

    for fm in "${KNOWN_FILE_MANAGER_DESKTOP_IDS[@]}"; do
        if [[ "${value}" == "${fm}" ]]; then
            return 0
        fi
    done

    return 1
}

configure_xfce_file_manager() {
    if ! is_xfce_desktop && ! xfce_config_present; then
        log "XFCE not detected (checked \$XDG_CURRENT_DESKTOP/\$DESKTOP_SESSION for 'xfce') and no ~/.config/xfce4 directory found; skipping XFCE helpers.rc update, since there is no evidence this is an XFCE session."
        return 0
    fi

    if ! xfce_config_present && ! command -v xfconf-query >/dev/null 2>&1 && ! command -v exo-open >/dev/null 2>&1; then
        log "XFCE desktop reported but no ~/.config/xfce4 directory or xfce4 tooling (xfconf-query/exo-open) found; skipping XFCE helpers.rc update rather than creating configuration for tooling that may not be installed."
        return 0
    fi

    local helpers_dir="${HOME}/.config/xfce4"
    local helpers_file="${helpers_dir}/helpers.rc"

    mkdir -p "${helpers_dir}"

    local previous_entry=""
    if [[ -f "${helpers_file}" ]]; then
        previous_entry="$(grep '^FileManager=' "${helpers_file}" || true)"
    fi

    if [[ "${previous_entry}" == "FileManager=${NEMO_DESKTOP_FILE}" ]]; then
        log "XFCE helpers.rc already sets FileManager=${NEMO_DESKTOP_FILE}; skipping."
        return 0
    fi

    log "XFCE helpers.rc currently has '${previous_entry:-no FileManager= line}'; changing it to FileManager=${NEMO_DESKTOP_FILE}, since XFCE's 'Open File Manager' action runs 'exo-open --launch FileManager', which reads this file (xdg-mime alone does not cover it)."

    XFCE_HELPERS_TMP="$(mktemp "${helpers_dir}/helpers.rc.XXXXXX")"

    if [[ -f "${helpers_file}" ]]; then
        grep -v '^FileManager=' "${helpers_file}" > "${XFCE_HELPERS_TMP}" || true
    fi
    printf 'FileManager=%s\n' "${NEMO_DESKTOP_FILE}" >> "${XFCE_HELPERS_TMP}"
    mv "${XFCE_HELPERS_TMP}" "${helpers_file}"
    XFCE_HELPERS_TMP=""

    log "XFCE helpers.rc updated: '${previous_entry:-<none>}' -> 'FileManager=${NEMO_DESKTOP_FILE}'. The 'Open File Manager' shortcut (exo-open --launch FileManager) will now launch Nemo."
}

configure_gsettings_default_file_manager() {
    local schema key raw_value current_value

    log "Searching gsettings schemas for a dedicated default-file-manager setting (distinct from xdg-mime, which some desktops mirror into their own gsettings key)..."
    schema="$(gsettings list-schemas 2>/dev/null | grep -iE 'default.*file.?manager|file.?manager.*default' | head -n1 || true)"

    if [[ -z "${schema}" ]]; then
        log "No gsettings schema exposing a default file manager setting was found; relying on the xdg-mime default set above."
        return 0
    fi

    key="$(gsettings list-keys "${schema}" 2>/dev/null | grep -iE '^(exec|command)$' | head -n1 || true)"

    if [[ -z "${key}" ]]; then
        log "Found gsettings schema '${schema}' but no recognizable exec/command key on it; skipping rather than guessing at a key name."
        return 0
    fi

    raw_value="$(gsettings get "${schema}" "${key}" 2>/dev/null || true)"
    current_value="${raw_value#\'}"
    current_value="${current_value%\'}"

    if [[ "${current_value}" == "nemo" || "${current_value}" == "${NEMO_DESKTOP_FILE}" ]]; then
        log "gsettings ${schema} ${key} is already set to '${current_value}'; skipping."
    elif value_is_known_file_manager "${current_value}"; then
        log "gsettings ${schema} ${key} is currently '${current_value:-<empty>}' (a recognized file manager, or unset); changing it to 'nemo'."
        gsettings set "${schema}" "${key}" "nemo"
        log "gsettings ${schema} ${key}: '${current_value:-<empty>}' -> 'nemo'."
    else
        log "Existing gsettings ${schema} ${key} value ('${current_value}') is not a recognized file manager launcher; leaving it untouched, since overwriting an unrecognized custom value could break the user's own configuration. Manual configuration may be needed."
    fi
}

configure_gsettings_home_shortcut() {
    local mk_schema home_type raw_home current_home

    log "Checking the media-keys schema's 'home' key, since on some desktops the Home-folder keyboard shortcut launches a file manager command directly instead of going through xdg-mime..."
    mk_schema="$(gsettings list-schemas 2>/dev/null | grep -iE 'settings-daemon\.plugins\.media-keys$' | head -n1 || true)"

    if [[ -z "${mk_schema}" ]]; then
        log "No media-keys gsettings schema found; skipping Home folder shortcut inspection."
        return 0
    fi

    if ! gsettings list-keys "${mk_schema}" 2>/dev/null | grep -qx 'home'; then
        log "${mk_schema} has no 'home' key; skipping Home folder shortcut inspection."
        return 0
    fi

    home_type="$(gsettings range "${mk_schema}" home 2>/dev/null | head -n1 || true)"

    if [[ "${home_type}" != "type s" ]]; then
        log "${mk_schema} home is a keyboard binding (${home_type}), not a launch command; the Home folder shortcut launches whichever app is the default file manager, which xdg-mime already configures, so no gsettings change is needed here."
        return 0
    fi

    raw_home="$(gsettings get "${mk_schema}" home 2>/dev/null || true)"
    current_home="${raw_home#\'}"
    current_home="${current_home%\'}"

    if [[ "${current_home}" == "nemo" || "${current_home}" == "${NEMO_DESKTOP_FILE}" ]]; then
        log "${mk_schema} home is already set to '${current_home}'; skipping."
    elif value_is_known_file_manager "${current_home}"; then
        log "${mk_schema} home is currently '${current_home:-<empty>}' (a recognized file manager, or unset); changing it to 'nemo'."
        gsettings set "${mk_schema}" home "nemo"
        log "${mk_schema} home: '${current_home:-<empty>}' -> 'nemo'."
    else
        log "Existing ${mk_schema} home value ('${current_home}') is not a recognized file manager launcher; leaving it untouched, since overwriting an unrecognized custom value could break the user's own configuration. Manual configuration may be needed."
    fi
}

configure_gnome_shell_dock_favorite() {
    local schema="org.gnome.shell"
    local key="favorite-apps"
    local raw_value list_body entry trimmed confirm_value
    local entries=() raw_entries=() recognized_indices=() idx

    log "Checking whether '${schema}' exposes '${key}', since GNOME Shell's dock/taskbar pins apps by desktop-file ID directly and launches that ID regardless of the xdg-mime default..."

    if ! gsettings list-schemas 2>/dev/null | grep -qx "${schema}"; then
        log "gsettings schema '${schema}' not found; skipping GNOME Shell dock favorite-apps check (not applicable outside GNOME Shell)."
        return 0
    fi

    if ! gsettings list-keys "${schema}" 2>/dev/null | grep -qx "${key}"; then
        log "gsettings schema '${schema}' has no '${key}' key; skipping GNOME Shell dock favorite-apps check."
        return 0
    fi

    raw_value="$(gsettings get "${schema}" "${key}" 2>/dev/null || true)"
    log "${schema} ${key} is currently: ${raw_value}"

    if [[ "${raw_value}" != \[*\] ]]; then
        log "${schema} ${key} value ('${raw_value}') is not in the expected array-of-strings format; skipping rather than guessing at its structure."
        return 0
    fi

    list_body="${raw_value#\[}"
    list_body="${list_body%\]}"

    IFS=',' read -r -a raw_entries <<< "${list_body}"
    for entry in "${raw_entries[@]}"; do
        trimmed="${entry#"${entry%%[![:space:]]*}"}"
        trimmed="${trimmed%"${trimmed##*[![:space:]]}"}"
        trimmed="${trimmed#\'}"
        trimmed="${trimmed%\'}"
        [[ -z "${trimmed}" ]] && continue
        entries+=("${trimmed}")
    done

    for entry in "${entries[@]}"; do
        if [[ "${entry}" == "${NEMO_DESKTOP_FILE}" ]]; then
            log "${NEMO_DESKTOP_FILE} is already pinned in ${schema} ${key}; skipping."
            return 0
        fi
    done

    for idx in "${!entries[@]}"; do
        if is_known_file_manager_desktop_id "${entries[idx]}"; then
            recognized_indices+=("${idx}")
        fi
    done

    if [[ "${#recognized_indices[@]}" -eq 0 ]]; then
        log "No known file manager desktop entry (nautilus.desktop, org.gnome.Nautilus.desktop, caja.desktop, pcmanfm.desktop, pcmanfm-qt.desktop, thunar.desktop, org.kde.dolphin.desktop) is currently pinned in ${schema} ${key}; not adding ${NEMO_DESKTOP_FILE}, since this script only replaces an existing pinned file manager rather than inventing a new pinned entry."
        return 0
    fi

    if [[ "${#recognized_indices[@]}" -gt 1 ]]; then
        log "Multiple recognized file manager entries are pinned in ${schema} ${key} (positions: ${recognized_indices[*]}); skipping rather than guessing which one to replace with ${NEMO_DESKTOP_FILE}."
        return 0
    fi

    local target_index="${recognized_indices[0]}"
    local previous_entry="${entries[target_index]}"
    entries[target_index]="${NEMO_DESKTOP_FILE}"

    log "${schema} ${key} has '${previous_entry}' pinned at position ${target_index}; replacing it with ${NEMO_DESKTOP_FILE}, preserving its position and every other entry."

    local new_value="["
    local first=1
    for entry in "${entries[@]}"; do
        if [[ "${first}" -eq 1 ]]; then
            first=0
        else
            new_value+=", "
        fi
        new_value+="'${entry}'"
    done
    new_value+="]"

    gsettings set "${schema}" "${key}" "${new_value}"

    confirm_value="$(gsettings get "${schema}" "${key}" 2>/dev/null || true)"
    log "${schema} ${key}: '${raw_value}' -> '${confirm_value}'."
}

configure_gsettings_file_manager() {
    if ! command -v gsettings >/dev/null 2>&1; then
        log "gsettings not found; skipping gsettings-based default file manager configuration (expected on non-GNOME-family systems)."
        return 0
    fi

    if is_gsettings_desktop; then
        configure_gsettings_default_file_manager
        configure_gsettings_home_shortcut
    else
        log "Desktop environment is not GNOME/Cinnamon/MATE/Unity/Budgie-like; skipping gsettings-based default file manager configuration, since those schemas would not apply here."
    fi

    configure_gnome_shell_dock_favorite
}

log_kde_note() {
    log "KDE Plasma detected: KDE has its own Default Applications settings UI rather than a stable, script-safe gsettings-style key, so this script relies on the xdg-mime/mimeapps.list default already set above. If Nemo is not picked up automatically, verify/set it manually under System Settings > Default Applications."
}

log_unknown_desktop_note() {
    local desktop_env="$1"
    log "No desktop-specific file manager handling applied for '${desktop_env}', since this script only has verified configuration paths for XFCE, GNOME-family desktops (via gsettings), and KDE; relying on the xdg-mime default set above."
}

find_nemo_desktop_file() {
    local dir
    local candidate_dirs=(
        "/usr/share/applications"
        "/usr/local/share/applications"
        "${HOME}/.local/share/applications"
    )

    for dir in "${candidate_dirs[@]}"; do
        if [[ -f "${dir}/${NEMO_DESKTOP_FILE}" ]]; then
            printf '%s/%s\n' "${dir}" "${NEMO_DESKTOP_FILE}"
            return 0
        fi
    done

    return 1
}

main() {
    require_command sudo

    if command -v nemo >/dev/null 2>&1; then
        log "Nemo is already installed (found 'nemo' on PATH); skipping installation and proceeding straight to verifying/configuring it as the default file manager."
    else
        local pkg_manager
        pkg_manager="$(detect_package_manager)"

        if [[ "${pkg_manager}" == "none" ]]; then
            err "no supported package manager found (looked for rpm-ostree, apt-get, dnf, pacman, zypper)"
            exit 1
        fi

        case "${pkg_manager}" in
            rpm-ostree)
                log "Detected 'rpm-ostree' on this system, so it is used even if 'dnf' is also present: rpm-ostree's presence is the reliable signal that this is an atomic/ostree-based system (e.g. Fedora Silverblue, Kinoite, Bazzite), where dnf cannot install system packages onto the running root filesystem."
                ;;
            apt)
                log "Detected 'apt-get' (and no rpm-ostree); treating this as a Debian/Ubuntu-family system."
                ;;
            dnf)
                log "Detected 'dnf' (and no rpm-ostree); treating this as a traditional, non-atomic Fedora/RHEL-family system."
                ;;
            pacman)
                log "Detected 'pacman'; treating this as an Arch/Manjaro-family system."
                ;;
            zypper)
                log "Detected 'zypper'; treating this as an openSUSE-family system."
                ;;
        esac

        log "Installing Nemo using ${pkg_manager}..."
        install_nemo "${pkg_manager}"

        if [[ "${pkg_manager}" == "rpm-ostree" ]]; then
            log "Nemo has been layered onto a new ostree deployment; it is not available in this running session."
            log "This is because 'rpm-ostree install' writes the package into a new, inactive deployment rather than the currently booted filesystem, so neither the 'nemo' binary nor nemo.desktop are visible to this login session yet."
            log "The new deployment is already staged and requires no further rpm-ostree command: it will be selected and booted into automatically the next time this machine reboots. (Optional: run 'rpm-ostree status' in a terminal to confirm it is listed as the pending/staged deployment.)"
            log "To finish, reboot now: either choose your desktop environment's own Reboot/Restart option from its system menu, or run 'systemctl reboot' in a terminal -- whichever is more convenient."
            log "After logging back in, open a terminal in this repository directory and run './install.sh' again. This is safe and expected: 'nemo' will now be on PATH, so the script will skip the install step above and go straight to the xdg-mime/desktop-environment configuration below, without attempting to reinstall anything."
            exit 0
        fi
    fi

    require_command nemo

    log "Locating the installed nemo.desktop file, since xdg-mime needs its filename (not just the 'nemo' binary on PATH) to register Nemo as a default handler..."

    local nemo_desktop_path
    if ! nemo_desktop_path="$(find_nemo_desktop_file)"; then
        err "nemo.desktop file not found after installation; cannot set Nemo as default file manager"
        exit 1
    fi

    log "Found ${NEMO_DESKTOP_FILE} in $(dirname "${nemo_desktop_path}")."

    require_command xdg-mime

    local desktop_env="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-unknown}}"
    log "Detected desktop environment: ${desktop_env} (from \$XDG_CURRENT_DESKTOP, falling back to \$DESKTOP_SESSION). This is used only to decide which desktop-specific steps below to attempt; xdg-mime performs the actual default-handler write regardless of desktop."

    local current_default
    current_default="$(xdg-mime query default "${NEMO_MIME_TYPE}" 2>/dev/null || true)"

    if [[ "${current_default}" == "${NEMO_DESKTOP_FILE}" ]]; then
        log "Nemo is already the default handler for ${NEMO_MIME_TYPE} (current value: '${current_default}'); skipping."
    else
        log "Current default handler for ${NEMO_MIME_TYPE}: '${current_default:-<none set>}'. Setting it to ${NEMO_DESKTOP_FILE}, since this is the mimeapps.list entry most desktops consult when a folder icon or 'Open Folder' action is launched."
        xdg-mime default "${NEMO_DESKTOP_FILE}" "${NEMO_MIME_TYPE}"
        current_default="$(xdg-mime query default "${NEMO_MIME_TYPE}" 2>/dev/null || true)"
        log "Default handler for ${NEMO_MIME_TYPE}: now '${current_default}'."
    fi

    configure_xfce_file_manager
    configure_gsettings_file_manager

    if is_kde_desktop; then
        log_kde_note
    fi

    if ! is_xfce_desktop && ! xfce_config_present && ! is_gsettings_desktop && ! is_kde_desktop; then
        log_unknown_desktop_note "${desktop_env}"
    fi

    printf '\n'
    log "Summary: Nemo is installed and set as the default handler for ${NEMO_MIME_TYPE}."

    if grep -qx 'Name=Files' "${nemo_desktop_path}" 2>/dev/null; then
        local summary_dir summary_candidate colliding_desktop=""
        local summary_dirs=(
            "/usr/share/applications"
            "/usr/local/share/applications"
            "${HOME}/.local/share/applications"
        )
        local collision_candidates=("org.gnome.Nautilus.desktop" "nautilus.desktop")

        for summary_dir in "${summary_dirs[@]}"; do
            for summary_candidate in "${collision_candidates[@]}"; do
                if [[ -f "${summary_dir}/${summary_candidate}" ]] && grep -qx 'Name=Files' "${summary_dir}/${summary_candidate}"; then
                    colliding_desktop="${summary_dir}/${summary_candidate}"
                    break 2
                fi
            done
        done

        if [[ -n "${colliding_desktop}" ]]; then
            log "Note: ${nemo_desktop_path} sets Name=Files, and ${colliding_desktop} also uses Name=Files, so Nemo will appear in your application menu/search as 'Files' -- the same label as the other installed file manager. The two are distinguished only by icon; to confirm which one you're launching, run 'nemo' in a terminal or open a folder directly."
        fi
    fi
}

main "$@"
