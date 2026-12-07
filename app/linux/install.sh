#!/bin/sh
# হিসাব ঘর — Linux ইনস্টলার (.sh)
# ব্যবহার: tar.gz খুলে এই ফোল্ডারে ./install.sh চালান।
set -e
cd "$(dirname "$0")"
TARGET="$HOME/.local/share/hisab-ghor"
mkdir -p "$TARGET" "$HOME/.local/bin" "$HOME/.local/share/applications"
cp -r . "$TARGET/"
ln -sf "$TARGET/hisab_ghor" "$HOME/.local/bin/hisab-ghor"
cat > "$HOME/.local/share/applications/hisab-ghor.desktop" <<EOF
[Desktop Entry]
Name=হিসাব ঘর
Exec=$TARGET/hisab_ghor
Icon=$TARGET/icon.png
Type=Application
Categories=Office;Finance;
EOF
echo "হিসাব ঘর ইনস্টল হয়েছে — অ্যাপ মেনু থেকে খুলুন, অথবা টার্মিনালে লিখুন: hisab-ghor"
