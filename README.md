# fifa16-emulator-run

One workflow, one script, one replaced file.

| Path | Purpose |
| --- | --- |
| `.github/workflows/bootflow.yml` | the only workflow; run it manually from the Actions tab |
| `run_bootflow.sh` | replaces exactly one entry in the shipped OBB and boots the game |
| `BootFlow_p5.luac.b64` | the replacement payload: `data\ux\flows\bootflow\BootFlow.lua`, compiled Lua 5.1 with a 32-bit size_t header |
| `big4.py` | EA BIG4 archive reader/rebuilder (`list`, `verify`, `cat`, `rebuild`, `compare`) |
| `chunk_ids.txt` | Google Drive chunk ids for `pack.tar` (the OBB + data tree) |
| `platform.ini`, `product.ini` | ini files pushed to the device data directory |

`run_bootflow.sh` does the same thing every time:

1. pushes `pack.tar` (obb + data) to the device and writes the ini;
2. pulls the OBB back and confirms `BootFlow.lua` appears exactly once in the archive;
3. rebuilds the archive with that one entry replaced;
4. compares the rebuilt tree with the original: 18,768 entries on both sides, same order, same names, no duplicate paths, no extra or missing paths, exactly one differing file;
5. pushes the rebuilt OBB, installs the APK, boots the game and captures screenshots.

Old `api28*` workflows, old `run_api28*` scripts and old payloads have been removed. Git history keeps them.
