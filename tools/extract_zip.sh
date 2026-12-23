#!/usr/bin/env bash
# Archive extraction helper for the Windows CI job (Git Bash on windows-latest).
#
# Why this exists: Git Bash on GitHub's windows-latest runners ships neither `unzip` nor a
# zip-capable `tar` (`/usr/bin/tar` is GNU tar, which cannot read zip archives), so the old
# `unzip -q ...` steps died with "unzip: command not found". This helper uses Windows' bundled
# bsdtar (`%SystemRoot%\System32\tar.exe`, libarchive — reads .zip and .tpz alike) and falls
# back to PowerShell's Expand-Archive on a `.zip` copy of the archive (Expand-Archive refuses
# the `.tpz` extension, which is a plain zip with a different name).
#
# Usage (from Git Bash, workspace root):
#   . tools/extract_zip.sh
#   extract_zip <archive> <destination-dir>
#
# Returns non-zero with a clear `::error::` line on failure. GNU tar / `unzip` are never used.
# Set EXTRACT_ZIP_PREFER_PS=1 to exercise the PowerShell fallback even when System32 bsdtar
# exists (used by the local verification run).

extract_zip() {
  local src="$1" dst="$2"
  local sysroot sysroot_u bsdtar
  sysroot="${SYSTEMROOT:-C:\\Windows}"
  sysroot_u="$(cygpath -u "$sysroot" 2>/dev/null || echo /c/Windows)"
  bsdtar="${sysroot_u}/System32/tar.exe"
  if [ ! -f "$bsdtar" ]; then
    bsdtar="/c/Windows/System32/tar.exe"
  fi

  if [ ! -f "$src" ]; then
    echo "::error::extract_zip: archive not found: $src" >&2
    return 1
  fi
  mkdir -p "$dst" || { echo "::error::extract_zip: cannot create $dst" >&2; return 1; }
  local win_src win_dst
  win_src="$(cygpath -w "$src")"
  win_dst="$(cygpath -w "$dst")"

  # Primary: System32 bsdtar (fast, reads zip/tpz by content, overwrites in place).
  if [ "${EXTRACT_ZIP_PREFER_PS:-0}" != "1" ] && [ -f "$bsdtar" ]; then
    if ! "$bsdtar" -xf "$win_src" -C "$win_dst"; then
      echo "::error::extract_zip: bsdtar failed to extract $src into $dst" >&2
      return 1
    fi
    return 0
  fi

  # Fallback: PowerShell Expand-Archive, from a .zip copy of the archive.
  local tmp_dir zip_copy ps_zip ps_dst
  tmp_dir="$(mktemp -d)" || { echo "::error::extract_zip: mktemp failed" >&2; return 1; }
  zip_copy="${tmp_dir}/archive.zip"
  cp "$src" "$zip_copy" || { echo "::error::extract_zip: cannot copy $src" >&2; return 1; }
  ps_zip="$(cygpath -w "$zip_copy")"
  ps_dst="$(cygpath -w "$dst")"
  if ! powershell.exe -NoProfile -NonInteractive -Command \
      "\$ErrorActionPreference = 'Stop'; try { Expand-Archive -LiteralPath '${ps_zip}' -DestinationPath '${ps_dst}' -Force } catch { Write-Error \$_.Exception.Message; exit 1 }"; then
    echo "::error::extract_zip: PowerShell Expand-Archive failed to extract $src into $dst" >&2
    rm -rf "$tmp_dir"
    return 1
  fi
  rm -rf "$tmp_dir"
  return 0
}
