#!/bin/bash
# Saves the Sarvam key the user has just copied to ~/.config/sarvam/api_key (readable by them only), then clears the
# clipboard. The key is not shown.
umask 077
k="$(pbpaste | grep -oE 'sk_[A-Za-z0-9_-]{12,}' | head -1)"        # (the key alone, or inside Sarvam's copied prompt)
if [[ ! "$k" =~ ^sk_[A-Za-z0-9_-]{12,}$ ]]; then
  echo "NOT SAVED: there is no Sarvam key (sk_...) in what you last copied. Copy the key, then run this again."
  exit 1
fi
mkdir -p "$HOME/.config/sarvam"
printf %s "$k" > "$HOME/.config/sarvam/api_key" && printf '' | pbcopy && echo "SAVED. Go back to the chat and say: key is saved"
