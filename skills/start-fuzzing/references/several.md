# Building several targets

1. **Build the first one alone**, through step 8. It settles the build, the run script, the limits, and the folder layout, which the others reuse.
2. **Take the next in the ranking**, and put each through steps 3 to 8. Every target needs its own planted bug.
3. **If you can start subagents**, you may then give each one subsystem. Tell it the subsystem, the check, the files to copy the pattern from, and these safety rules. Let each write only its own target, corpus, and dictionary, and plant its bug in its own copy of the project. You own the shared files and the record.
4. **Share the limits.** The caps in [limits.md](limits.md) cover all the targets together, so run no more at once than the workers it allows.
5. **Replay each finding yourself** before you report it, then write one report that covers them all.

Stop early if two targets in a row find nothing and the parts that are left score 2 or less. Say which parts remain.
