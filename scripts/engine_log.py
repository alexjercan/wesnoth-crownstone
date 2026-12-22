"""Shared check for engine errors in Wesnoth test output."""

# Headless runs have no display, so animated map halos have no texture. This
# is not a game error.
IGNORED = ("error halo: no texture found for current halo animation frame",)


def has_engine_error(output: str) -> bool:
    return any(" error " in line and not any(text in line for text in IGNORED)
               for line in output.splitlines())
