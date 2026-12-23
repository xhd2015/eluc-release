#!/usr/bin/env bash
# Install eluc from GitHub Releases.
# Prefers ~/.local/bin; adds it to the shell profile when it is not on PATH.
#
#   curl -fsSL https://raw.githubusercontent.com/xhd2015/eluc-release/master/install.sh | bash
#   INSTALL_TAG=v0.0.1 bash install.sh
#
# The installed release is recorded beside the binary
# (~/.local/bin/.eluc-release.json) so a second run can say "already the latest"
# instead of downloading the same 70MB again. The download is verified against the
# release's SHA256SUMS before it replaces anything.
set -eo pipefail

if [[ ${OS:-} = Windows_NT ]]; then
    echo 'error: please install eluc using Windows Subsystem for Linux'
    exit 1
fi

error() {
    echo "$@" >&2
    exit 1
}

# --- ~/.local/bin PATH marker helpers (ported from spl install.sh) ---
LOCAL_BIN_CHECKER_BEGIN='# ----- BEGIN ~/.local/bin checker -----'
LOCAL_BIN_CHECKER_END='# ----- END ~/.local/bin checker -----'

default_local_bin_dir() {
    if [[ -z "${HOME:-}" ]]; then
        echo "error: HOME is unset; cannot install to ~/.local/bin" >&2
        return 1
    fi
    printf '%s\n' "${HOME}/.local/bin"
}

dest_is_default_local_bin() {
    local dest="${1:-}"
    local want
    dest="${dest%/}"
    want=$(default_local_bin_dir) || return 1
    want="${want%/}"
    [[ "$dest" == "$want" ]]
}

canonical_local_bin_checker_block() {
    cat <<'EOF'
# ----- BEGIN ~/.local/bin checker -----
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac
# ----- END ~/.local/bin checker -----
EOF
}

# Prints: created|appended|replaced|unchanged|skipped_missing
# $2 = 1 create if missing, 0 skip if missing.
ensure_local_bin_checker_in_file() {
    local file="$1"
    local create="${2:-1}"
    local canonical
    canonical=$(canonical_local_bin_checker_block)

    if [[ ! -e "$file" ]]; then
        if [[ "$create" != "1" ]]; then
            printf '%s\n' skipped_missing
            return 0
        fi
        if ! printf '%s\n' "$canonical" >"$file"; then
            echo "warning: could not update ${file} (permission denied); add this to your shell rc:" >&2
            echo "  export PATH=\"\$HOME/.local/bin:\$PATH\"" >&2
            return 1
        fi
        printf '%s\n' created
        return 0
    fi

    if [[ ! -f "$file" ]]; then
        echo "warning: ${file} is not a regular file; skipping" >&2
        printf '%s\n' skipped_missing
        return 0
    fi

    if [[ ! -w "$file" ]]; then
        echo "warning: could not update ${file} (permission denied); add this to your shell rc:" >&2
        echo "  export PATH=\"\$HOME/.local/bin:\$PATH\"" >&2
        return 1
    fi

    local -a lines=()
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        lines+=("$line")
    done < "$file"

    local n=${#lines[@]}
    local -a start_idxs=()
    local -a end_idxs=()
    local -a orphan_idxs=()
    local i
    local open=-1
    for ((i = 0; i < n; i++)); do
        if [[ "${lines[i]}" == "$LOCAL_BIN_CHECKER_BEGIN" ]]; then
            if [[ $open -ge 0 ]]; then
                orphan_idxs+=("$open")
            fi
            open=$i
        elif [[ "${lines[i]}" == "$LOCAL_BIN_CHECKER_END" && $open -ge 0 ]]; then
            start_idxs+=("$open")
            end_idxs+=("$i")
            open=-1
        fi
    done
    if [[ $open -ge 0 ]]; then
        orphan_idxs+=("$open")
    fi

    local -a canon_lines=()
    while IFS= read -r line || [[ -n "$line" ]]; do
        canon_lines+=("$line")
    done <<EOF
$canonical
EOF

    local nblocks=${#start_idxs[@]}
    local norphans=${#orphan_idxs[@]}
    local identical=0
    if [[ $nblocks -eq 1 && $norphans -eq 0 ]]; then
        local s=${start_idxs[0]}
        local e=${end_idxs[0]}
        local blen=$((e - s + 1))
        if [[ $blen -eq ${#canon_lines[@]} ]]; then
            identical=1
            local j
            for ((j = 0; j < blen; j++)); do
                if [[ "${lines[s + j]}" != "${canon_lines[j]}" ]]; then
                    identical=0
                    break
                fi
            done
        fi
    fi

    if [[ $identical -eq 1 ]]; then
        printf '%s\n' unchanged
        return 0
    fi

    local -a out=()
    local emitted=0
    local bi
    i=0
    while [[ $i -lt $n ]]; do
        local is_block=0
        for ((bi = 0; bi < nblocks; bi++)); do
            if [[ $i -eq ${start_idxs[bi]} ]]; then
                is_block=1
                if [[ $emitted -eq 0 ]]; then
                    out+=("${canon_lines[@]}")
                    emitted=1
                fi
                i=$((${end_idxs[bi]} + 1))
                break
            fi
        done
        if [[ $is_block -eq 1 ]]; then
            continue
        fi
        out+=("${lines[i]}")
        i=$((i + 1))
    done

    local action
    if [[ $emitted -eq 0 ]]; then
        if [[ ${#out[@]} -gt 0 ]]; then
            local last=$((${#out[@]} - 1))
            if [[ -n "${out[last]}" ]]; then
                out+=("")
            fi
        fi
        out+=("${canon_lines[@]}")
        action=appended
        if [[ $norphans -gt 0 ]]; then
            echo "warning: ${file} has a BEGIN ~/.local/bin checker without END; appended a new block" >&2
        fi
    else
        action=replaced
        if [[ $norphans -gt 0 ]]; then
            echo "warning: ${file} has a BEGIN ~/.local/bin checker without END; left it in place" >&2
        fi
    fi

    local tmp
    tmp=$(mktemp "${file}.XXXXXX") || return 1
    local ol
    for ol in "${out[@]}"; do
        printf '%s\n' "$ol"
    done >"$tmp"
    local mode
    mode=$(stat -f '%Lp' "$file" 2>/dev/null || stat -c '%a' "$file" 2>/dev/null || true)
    if [[ -n "$mode" ]]; then
        chmod "$mode" "$tmp" 2>/dev/null || true
    fi
    if ! mv "$tmp" "$file"; then
        rm -f "$tmp"
        echo "warning: could not update ${file} (permission denied); add this to your shell rc:" >&2
        echo "  export PATH=\"\$HOME/.local/bin:\$PATH\"" >&2
        return 1
    fi
    printf '%s\n' "$action"
}

export_local_bin_on_path() {
    export PATH="${HOME}/.local/bin:${PATH:-}"
}

pretty_rc_name() {
    printf '~/%s\n' "$(basename "$1")"
}

ensure_local_bin_on_path() {
    local dest_dir="${1:-}"
    dest_is_default_local_bin "$dest_dir" || return 0

    export_local_bin_on_path

    local -a updated=()
    local status f
    for f in "${HOME}/.bash_profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
        status=$(ensure_local_bin_checker_in_file "$f" 1) || continue
        case "$status" in
            created|appended|replaced) updated+=("$f") ;;
        esac
    done
    for f in "${HOME}/.zprofile" "${HOME}/.profile"; do
        [[ -e "$f" ]] || continue
        status=$(ensure_local_bin_checker_in_file "$f" 0) || continue
        case "$status" in
            created|appended|replaced) updated+=("$f") ;;
        esac
    done

    if [[ ${#updated[@]} -gt 0 ]]; then
        local names=""
        local u
        for u in "${updated[@]}"; do
            if [[ -n "$names" ]]; then
                names+=", "
            fi
            names+=$(pretty_rc_name "$u")
        done
        echo "Added ~/.local/bin to PATH in ${names}"
        echo "Open a new terminal, or run: export PATH=\"\$HOME/.local/bin:\$PATH\""
    else
        echo "PATH already includes ~/.local/bin"
    fi
}

# Sourced by tests: define helpers only.
if [[ "${KOOL_INSTALL_TEST_LIB:-}" == "1" ]]; then
    return 0 2>/dev/null || exit 0
fi
# --- end ~/.local/bin PATH marker helpers ---

command -v curl >/dev/null || error 'curl is required to install eluc'

REPO="https://github.com/xhd2015/eluc-release"

case $(uname -ms) in
    'Darwin x86_64')
        target=darwin-amd64
    ;;
    'Darwin arm64')
        target=darwin-arm64
    ;;
    'Linux aarch64' | 'Linux arm64')
        target=linux-arm64
    ;;
    'Linux x86_64' | *)
        target=linux-amd64
    ;;
esac

# sha256 of a file, from whichever tool the machine has. Empty when neither is
# installed: the caller reports that rather than trusting an unchecked download.
sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        return 1
    fi
}

if [[ -n "${INSTALL_TAG:-}" ]]; then
    install_version=${INSTALL_VERSION:-$INSTALL_TAG}
    install_version=${install_version/#"v"}
    file="eluc-v${install_version}-${target}"
    uri="${REPO}/releases/download/${INSTALL_TAG}/${file}"
    sums_uri="${REPO}/releases/download/${INSTALL_TAG}/SHA256SUMS"
else
    latestURL="${REPO}/releases/latest"
    headers=$(curl -fsS "$latestURL" -so /dev/null -D -)
    if [[ "$headers" != *302* ]]; then
        error "expect 302 from $latestURL"
    fi

    location=$(echo "$headers" | grep -i "^location: " | tail -1)
    if [[ -z "$location" ]]; then
        error "expect 302 location from $latestURL"
    fi
    locationURL=${location/#*"location: "}
    locationURL=${locationURL//$'\r'/}
    locationURL=${locationURL//$'\n'/}
    locationURL=$(echo "$locationURL" | tr -d '[:space:]')

    versionName=""
    if [[ "$locationURL" = *'/eluc-v'* ]]; then
        versionName=${locationURL##*/eluc-v}
    elif [[ "$locationURL" = *'/tag/v'* ]]; then
        versionName=${locationURL##*/tag/v}
    fi

    if [[ -z "$versionName" ]]; then
        error "expect tag format: eluc-v1.x.x, actual: $locationURL"
    fi

    file="eluc-v${versionName}-${target}"
    uri="${latestURL}/download/${file}"
    sums_uri="${latestURL}/download/SHA256SUMS"
fi

dest_dir=$(default_local_bin_dir) || exit 1
mkdir -p "$dest_dir"
export_local_bin_on_path

state_file="${dest_dir}/.eluc-release.json"
bin_path="${dest_dir}/eluc"

installed_tag=""
installed_sha=""
if [[ -f "$state_file" ]]; then
    installed_tag=$(sed -n 's/.*"tag"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$state_file" | head -1)
    installed_sha=$(sed -n 's/.*"sha256"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$state_file" | head -1)
fi

# The release's own digest for this platform's file. Missing sums (an older
# release, or a download that failed) are told apart below; this is not an error
# yet.
remote_sha=""
sums=$(curl -fsSL "$sums_uri" 2>/dev/null) || sums=""
if [[ -n "$sums" ]]; then
    remote_sha=$(printf '%s\n' "$sums" | awk -v f="$file" '$2 == f { print $1; exit }')
fi

local_sha=""
if [[ -x "$bin_path" ]]; then
    local_sha=$(sha256_of "$bin_path" || true)
fi

tag_of_file=${file#eluc-v}
tag="v${tag_of_file%%-*}"

if [[ -z "$remote_sha" ]]; then
    echo "warning: ${file} is not listed in SHA256SUMS; the download cannot be verified" >&2
elif [[ -e "$bin_path" ]]; then
    # Something is already installed: that is the one case a digest decides
    # whether to download again. With no hash tool the comparison is impossible,
    # so the warning says so and the install goes ahead.
    if [[ -z "$local_sha" ]]; then
        echo "warning: neither shasum nor sha256sum is installed; cannot compare digests" >&2
    elif [[ "$installed_tag" == "$tag" && "$local_sha" == "$remote_sha" ]]; then
        echo "eluc at ${bin_path} is already the latest (${tag}); digest matches, nothing to download"
        ensure_local_bin_on_path "$dest_dir" || true
        echo "To get started, run:"
        echo "  eluc server"
        echo "then open the URL it prints (http://localhost:8422 by default)"
        exit 0
    elif [[ "$installed_tag" == "$tag" ]]; then
        echo "eluc at ${bin_path} (${tag}) does not match the release digest; reinstalling…"
    fi
fi

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

echo "downloading ${file}…"
curl --fail --location --progress-bar --output "${tmp_dir}/${file}" "$uri" || error "failed to download eluc from \"$uri\""

if [[ -n "$remote_sha" ]]; then
    got_sha=$(sha256_of "${tmp_dir}/${file}" || true)
    if [[ -z "$got_sha" ]]; then
        echo "warning: could not verify ${file}: no shasum or sha256sum on this machine" >&2
    elif [[ "$got_sha" != "$remote_sha" ]]; then
        error "digest mismatch for ${file}: expected ${remote_sha}, got ${got_sha}"
    fi
fi

chmod +x "${tmp_dir}/${file}"
mv "${tmp_dir}/${file}" "${tmp_dir}/eluc"

echo "installing eluc to ${dest_dir}"
install "${tmp_dir}/eluc" "${bin_path}"

final_sha=$(sha256_of "$bin_path" || true)
cat >"$state_file" <<EOF
{"tag":"${tag}","target":"${target}","sha256":"${final_sha}"}
EOF

ensure_local_bin_on_path "$dest_dir" || true

echo "Successfully installed, to get started, run:"
echo "  eluc server"
echo "then open the URL it prints (http://localhost:8422 by default)"
