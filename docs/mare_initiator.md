# Mare initiator

One node per act-ready mare. It owns her proactive path: the quiet-moment scan, her pacing, the
placeable options, the reasoning, the walk, the arrival and the ask. The scan forms her options
only when the dialogue's one reasoning call can take them. It never owns the act and never writes
the player's hint.

A live act does not block the scan, the reasoning or the walk; it only blocks the start. When
`act_lock.acquire` returns null the route closes and retries. One route lives per mare, and a serial
cancels a late reasoning reply.

The node keeps her body handle and hands it to the route and the placeable-option reads. Pacing is
stored in the per-mare mod row so a recreated node reads the same wait. Heat shortens the
wait through the per-mare Heat node. The reasoning and the ask are the dialogue service's; a yes
builds the shared start request and calls the same lock.
