#!/bin/bash
# Stage the lcosrepo1 lcos-beta suite (UNSIGNED). Never touches dists/excalibur or pool/.
# Usage: stage-lcos-beta.sh <lcosrepo1 checkout> <lcos-live checkout>
# Beta debs go to apt/pool-beta/ (NOT apt/pool/): the excalibur indexes are made with
# "apt-ftparchive packages pool", so nothing under pool-beta can ever enter excalibur.
# Beta set =
#   every deb in lcos-live config/packages.chroot
#   + every deb in <lcosrepo1>/repo-only/ (overlay-only; not on the ISO;
#     SHA256SUMS is required and verified)
#   + the overlay's Devuan-backports firmware/Mesa copies from pool/
#     (byte-identical copies; git stores identical files once).
set -euo pipefail
REPO=$(realpath "$1"); LIVE=$(realpath "$2")
AF=${AF:-$(command -v apt-ftparchive || echo /workspace/lcos-1.1-beta-plan/tools/x/usr/bin/apt-ftparchive)}
[ -x "$AF" ] || { echo "apt-ftparchive not found (set AF=)" >&2; exit 1; }
# The ISO recipe's debs must match its own SHA256SUMS (every top-level deb listed, all OK).
[ -f "$LIVE/config/packages.chroot/SHA256SUMS" ] || { echo "lcos-live SHA256SUMS missing" >&2; exit 1; }
( cd "$LIVE/config/packages.chroot" && sha256sum -c --quiet SHA256SUMS )
for f in "$LIVE"/config/packages.chroot/*.deb; do
	grep -q "  $(basename "$f")\$" "$LIVE/config/packages.chroot/SHA256SUMS" || { echo "not in lcos-live SHA256SUMS: $f" >&2; exit 1; }
done
cd "$REPO/apt"
before=$(cd dists/excalibur && sha256sum InRelease Release Release.gpg main/*/Packages* | sha256sum)
rm -rf pool-beta dists/lcos-beta
place() { # deb
	local f="$1" src dest
	src=$(dpkg-deb -f "$f" Source | sed 's/ .*//'); [ -n "$src" ] || src=$(dpkg-deb -f "$f" Package)
	local d="pool-beta/main/${src:0:1}/$src"; mkdir -p "$d"
	dest="$d/$(basename "$f")"
	if [ -e "$dest" ]; then
		cmp -s "$f" "$dest" || { echo "conflict: $dest already staged with different bytes" >&2; exit 1; }
		return 0
	fi
	cp -p "$f" "$dest"
}
for f in "$LIVE"/config/packages.chroot/*.deb; do place "$f"; done
if [ -d "$REPO/repo-only" ]; then
	[ -f "$REPO/repo-only/SHA256SUMS" ] || { echo "repo-only/SHA256SUMS missing" >&2; exit 1; }
	( cd "$REPO/repo-only" && sha256sum -c --quiet SHA256SUMS )
	for f in "$REPO"/repo-only/*.deb; do
		[ -e "$f" ] || continue
		place "$f"
	done
fi
for f in pool/main/f/firmware-nonfree/*.deb pool/main/m/mesa/*.deb; do place "$f"; done
for a in amd64 i386 all; do
	mkdir -p dists/lcos-beta/main/binary-$a
	"$AF" packages --arch $a pool-beta > dists/lcos-beta/main/binary-$a/Packages
	gzip -9n -c dists/lcos-beta/main/binary-$a/Packages > dists/lcos-beta/main/binary-$a/Packages.gz
done
"$AF" -c apt-ftparchive-release-lcos-beta.conf release dists/lcos-beta > /tmp/lcos-beta-Release.$$
mv /tmp/lcos-beta-Release.$$ dists/lcos-beta/Release
after=$(cd dists/excalibur && sha256sum InRelease Release Release.gpg main/*/Packages* | sha256sum)
[ "$before" = "$after" ] || { echo "excalibur changed!" >&2; exit 1; }
git -C "$REPO" diff --quiet HEAD -- apt/dists/excalibur apt/pool apt/apt-ftparchive-release.conf || { echo "excalibur/pool differs from HEAD!" >&2; exit 1; }
# A pool-beta deb whose bytes are not already in pool/ is Beta-only (1.1 packages,
# repo-only extras). Those must not appear in pool/ under any name.
sha256sum -- pool/main/*/*/*.deb 2>/dev/null | awk '{print $1}' | sort -u > /tmp/pool-shas.$$
fail=0
while IFS= read -r -d '' f; do
	s=$(sha256sum "$f" | awk '{print $1}')
	if grep -qx "$s" /tmp/pool-shas.$$; then
		continue
	fi
	base=$(basename "$f")
	if find pool -name "$base" | grep -q .; then
		echo "beta-only deb also present in pool/: $base" >&2
		fail=1
	fi
done < <(find pool-beta -name '*.deb' -print0)
rm -f /tmp/pool-shas.$$
[ "$fail" = 0 ] || exit 1
echo "lcos-beta staged: $(find pool-beta -name '*.deb' | wc -l) debs; Release SHA256 $(sha256sum dists/lcos-beta/Release | cut -d' ' -f1)"
