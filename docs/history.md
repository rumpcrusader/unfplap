# History

History is the lasting record and the memory. It has no live state: the Act grades, history stores.

`commit_summary(summary)` writes the act's history row, her impression and the peak in one call,
then saves the mod state. A completed act also reports itself once to the game's bond store through
its stable intimacy note; a stop or an early end is not completed intimacy and is not reported. The
summary writes no intimacy world event, so the bond store's call/event handshake cannot count the
same act twice. `note(...)` writes the one fixed-wording apology event; the cancelled, climax and
stop values remain in the enum for older callers but write nothing, because they were intimacy
events the dynamic store would count as acts. The peak store and the relationship note survive the
act and the world.

Memory rows live here: the act row, the impressions, the witnesses and the line queue the dialogue
service reads. There is no separate memory service.
