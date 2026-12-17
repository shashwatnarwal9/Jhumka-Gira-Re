# Limitations

Collected during development; finalized in M8.

- Android only (ADR-0001); targetSdk 35 is fine for sideloading but Google Play now needs 36 (HANDOFF §5).
- Tracker history is kept 30 days by Amazon Location (ADR-0003).
- Replay demos show time-compressed stay durations (ADR-0006).
- GPS accuracy in dense markets is 20-50 m; the 40 m stay radius plus the 75 m two-fix leave rule absorb
  most jitter, but a very noisy fix stream can split or merge stays.
