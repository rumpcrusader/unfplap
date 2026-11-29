# Act lock

`act_lock` is the one live act's ownership, serial and lifetime. It is a plain process object, not
a Node: the entry owns it and it needs no tree or per-frame work.

`acquire(request)` returns null while an act is live; otherwise it allocates the act's serial and
event id, asks the entry's act factory for the Act node and holds it. `release(act)` is called by
the Act node's `_exit_tree` and only the holder releases. `active()` is the read the entry's
prompt-note forward uses.

The lock holds no act rule and no act value. It is the only writer of "an act is live" and the only
place the serial is allocated. It persists the serial floor in the mod state so no act repeats.
