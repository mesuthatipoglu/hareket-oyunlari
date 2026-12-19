#!/bin/bash
# Parse-check every GDScript file in the Godot project.
cd "$(dirname "$0")/../game"
fail=0
for f in $(find . -name '*.gd' -not -path './.godot/*' | sed 's|^\./||'); do
  out=$(timeout 60 godot --headless --path . --check-only --script "res://$f" 2>&1 | grep -E "SCRIPT ERROR|Parse Error|ERROR: Failed" | grep -v "does not inherit from 'SceneTree'\|MainLoop" )
  if [ -n "$out" ]; then echo "--- $f"; echo "$out" | head -8; fail=1; fi
done
exit $fail
