# Anywhere probe

Small tools to test ⌥-click in other apps without clicking by hand. They need the
Accessibility permission of the process that runs them (Terminal, or the tool you
launch them from).

```
swiftc -O main.swift ../../LearnLayer/Anywhere/AccessibilityReader.swift -o /tmp/axprobe   # read as ⌥-click would
swiftc click.swift -o /tmp/axclick      # send an ⌥-click at x y
swiftc key.swift -o /tmp/axkey          # send a key (53 = Esc)
swiftc tree.swift -o /tmp/axtree        # print an app's accessibility tree (what LearnLayer's stage shows)
swiftc press.swift -o /tmp/axpress      # press a button by its title
swiftc -O region.swift ../../LearnLayer/Anywhere/QuestionRegion.swift -o /tmp/axregion   # a question's region in a window picture
```

`quiz.html` is a Moodle-like test page (MathJax, parts a/b).

A LearnLayer build launched directly from a trusted Terminal
(`…/LearnLayer.app/Contents/MacOS/LearnLayer`) uses that Terminal's
Accessibility permission, so it can be tested without granting it again after
every build.

`axregion <window.png> <x> <y> [--figure] [--accurate]` finds the question at a
point in a picture of a window (`screencapture -l<window id> -o w.png`, or any
2× screenshot): where it starts and ends, whether it has a figure, and the crop
that would go to the model (saved to `/tmp/axregion.jpg`). No permission needed.
