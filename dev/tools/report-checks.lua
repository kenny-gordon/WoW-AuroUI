-- The in-game checks (Docs/InGameChecks.md) that AuroUI's self-checks prove
-- on their own, for dev/tools/report.lua. needs: self-check keys
-- ("Module:id", see AuroEngine/Report.lua) that must each have passed; line:
-- text that starts the check in Docs/InGameChecks.md (dev/tests/report.lua
-- makes sure it is there). note: what the eyes still have to confirm; such a
-- check shows as [part], to tick only once that is seen.
return {
    { section = "M2b", needs = { "AuroEngine:log.kept" },
      line = "After `/reload`, `/auro logs` still shows the previous session.",
      note = "The saved log held an earlier session's entries after a reload." },
    { section = "M2b", needs = { "AuroEngine:log.debugKept", "AuroEngine:command:/auro debug" },
      line = "`/auro debug` turns detailed logging on and stays on after `/reload`;",
      note = "Detailed logging was still on after a reload; turning it off again is not proven." },
    { section = "M1", needs = { "AuroEngine:layout.combatClosed", "AuroEngine:layout.combatRefused" },
      line = "Starting a fight (attack a training dummy) while dragging drops the mover",
      note = "Combat closed the editor and refused /auro unlock; the chat line is not proven." },
    { section = "M2b", needs = { "AuroEngine:share.filled" },
      line = "`/auro report code` opens a small window with a code in a one-line box, starting",
      note = "A copy window held all its text and had room for it. That the text could be seen is NOT proven; reading a pasted code proves the copy." },
    { section = "M11", needs = { "AuroChat:history.kept" },
      line = "`/reload`, then log out and in: the main window's last lines come",
      note = "The last session's chat history was there at login; look at the end marker." },
    { section = "M11", needs = { "AuroChat:line.shown CHANNEL" },
      line = "Channel names (CHT-11): Trade and General lines read `[2. T]` and",
      note = "Channel lines reached a chat window; how the names look is not proven." },
}
