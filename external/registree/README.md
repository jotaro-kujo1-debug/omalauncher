# Registree broker (woven into OmaDeck)

GoRustyTree broker, Mikal's own code, from RustyTree-public branch
registree-heart head 6aa603d. Cross-compiled linux/arm64 static in CI into
the rootfs overlay at usr/local/bin/registree-broker, autostarted with the
Plasma Mobile session, loopback 127.0.0.1:47610, journal at
/var/lib/registree/journal.jsonl (universal cloud save: session/profile/
window state as tiny hash-chained records, replayed on any seat).
Window-create held until the LiberNT NT-answerer seat replies.
ARM test: scripts/test-broker-arm.py under qemu-aarch64-static in CI.
Membrane proof only until it runs on the phone. established=false.
