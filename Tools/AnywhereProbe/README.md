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
```

`quiz.html` is a Moodle-like test page (MathJax, parts a/b).

A LearnLayer build launched directly from a trusted Terminal
(`…/LearnLayer.app/Contents/MacOS/LearnLayer`) uses that Terminal's
Accessibility permission, so it can be tested without granting it again after
every build.
