"""Build tests/.build/book-real: the harness world with the book's dust limits
(MIN_POOL_MIA = 1 MIA, MIN_CLEAR_USTX = 1 STX) at their production values.
"""
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TESTS / 'lib'))
sys.path.insert(0, str(TESTS / 'harness'))
from sources import project, write_project
from build import harness_files

if __name__ == '__main__':
    write_project(project('book-real'), *harness_files(dust_limits=[]))
