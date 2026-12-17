# AquaAnimon

## Co-op raids over Roblox friends

Run the same loader on both computers. No external relay is required.

1. Become Roblox friends and allow friends to join your experience.
2. In **Boss Hunt**, choose **Co-op Raid Role → Host** on one account and **Member** on the other.
3. Enter the other account's Roblox username, then click **Apply Raid Partner** on each computer.
4. Enable the same boss hunts and save each account's own party. For Remote Raid Pass, choose the matching Raid Loader profile.
5. Enable **Auto Hop Server** on Host. Member follows Host instead of choosing random servers.

Host waits for the partner to be in its server before hunting. In the raid lobby, Member submits its verified lineup and readies first; Host waits for that exact Member's Ready. Neither account needs to share account credentials.

The friend-location API has an approximately 30-second cache. A full server or hidden join permission can delay following. Host selects servers with at least two free slots, but Roblox does not reserve the second slot.

If the partner is missing or not ready near the game's automatic lobby timeout, the script leaves the lobby and retries instead of intentionally starting alone. Host waits for the partner's raid/catch phase to finish before auto-hopping. **Off** keeps solo behavior.

## Tests

The tests use simulated game state and do not teleport or start raids. With the standalone Luau CLI installed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\run.ps1 -Luau "C:\path\to\luau.exe"
```
