# Triage introducer

A Cloudflare Worker that introduces a paired phone to its computer when no direct way in works (no router forwarding,
a changed home address, a strict network). Computers keep one WebSocket open (`/c/<token>`); a phone posts its
internet address to `/knock/<token>`; the computer opens its router toward the phone and answers with its own fresh
address; then they connect straight to each other over QUIC, encrypted with their pairing keys. Nothing else passes
through here.

Deployed by Cloudflare Workers Builds from this folder (root directory `relay`).
