# CORE_REQUESTS (Şehir Koşusu / Karlı Dağ Kaçışı)

1. `tools/lint.sh`: a script that extends `MotionGame` (directly or via `RunnerBase`) fails stand-alone with
   "Failed to compile depended scripts" because `core/motion_game.gd` uses autoloads. The lint filter only
   ignores "Identifier not found: Audio…". Workaround used: each such script contains a harmless
   `_autoload_probe()` that references `Audio`. Better: add `Failed to compile depended scripts` to the
   grep -v list in lint.sh and drop the probes.
2. Optional: a `MotionGame.hands_apart_up()` helper (both wrists above the head and > 0.3*height apart)
   would let other games share the "arms-open trick" check (currently `RunnerBase.arms_open()`).
