#!/usr/bin/env bash

# ==============================================================================
# Module OPSEK - Lockdown Mode
# ==============================================================================

# Lockdown Mode cannot be enabled programmatically on macOS. The real toggle
# lives in System Settings → Privacy & Security → Lockdown Mode and requires a
# restart. The GUI surfaces this as a manual protection with an Apple support
# link; this module is intentionally left empty so no script path suggests the
# feature can be applied automatically.
