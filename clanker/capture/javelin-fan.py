"""Record one of the three Javelin Fan comparison fixtures."""

import sys

# Leave no generated files in the capture source directory.
sys.dont_write_bytecode = True
from record import main

if __name__ == "__main__":
    main(fan_only=True)
