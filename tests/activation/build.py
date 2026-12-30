"""Build tests/.build/activation: CCIP-028 executed through the real DAO.

The harness world (tests/harness) plus the proposal, with the DAO side taken
from mainnet: base-dao, ccd001-direct-execute and
ccd002-treasury-mia-rewards-v3 are Clarinet requirements, deployed in simnet
at their mainnet principals with fresh state. Book and vault point at them
instead of the harness DAO/treasury stand-ins. sBTC stays the local
(mintable) ledger.

The earlier CCIP-028 deployment that the proposal shuts off is in ./fixtures:
the exact mainnet sources, deployed here as earlier-book, earlier-vault and
earlier-proposal.
"""
import hashlib
import sys
from pathlib import Path

TESTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TESTS / 'lib'))
sys.path.insert(0, str(TESTS / 'harness'))
from sources import BOOK, PROPOSAL, VAULT, contract, project, replace_all, write_project
from build import REPLACEMENTS, harness_files

DAO = 'SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH'
REQUIREMENTS = [f'{DAO}.base-dao', f'{DAO}.ccd001-direct-execute', f'{DAO}.ccd002-treasury-mia-rewards-v3']

# The earlier deployment on mainnet: address, and per contract its fixture and sha256.
EARLIER = "'SP287ZSWRHF9NJEM0RE4SC5E9X6MVQCA8DTTQCC1P"
EARLIER_CONTRACTS = {
    BOOK: ('earlier-book', '06d81b882c6b07a73564978e07d6f65151e80300af38f49ae7b9090a55306a79'),
    VAULT: ('earlier-vault', 'c300ab4a58395cb9564aaaa7c4388314154684d7c00a1b353a7dd23534074601'),
    PROPOSAL: ('earlier-proposal', 'bd21cc2ce734ac20ec010141d50d48b468ecde9184c029b86bb682f28da93f16'),
}

# base-dao construct proposal: the test passes in the 5 approvers, construct
# enables Direct Execute with them, threshold 3 and a 1000-block sunset.
BOOTSTRAP = f'''
(impl-trait '{DAO}.proposal-trait.proposal-trait)
(define-data-var approvers (list 5 principal) (list))
(define-constant OWNER tx-sender)
(define-public (configure (who (list 5 principal)))
 (begin (asserts! (is-eq tx-sender OWNER) (err u1))
 (asserts! (is-eq (len who) u5) (err u2)) (ok (var-set approvers who))))
(define-private (enable (who principal))
 (contract-call? '{DAO}.ccd001-direct-execute set-approver who true))
(define-public (execute (sender principal))
 (begin
  (asserts! (is-eq contract-caller '{DAO}.base-dao) (err u1))
  (try! (contract-call? '{DAO}.base-dao set-extension '{DAO}.ccd001-direct-execute true))
  (try! (contract-call? '{DAO}.base-dao set-extension 'SP2PABAF9FTAJYNFZH93XENAJ8FVY99RRM50D2JG9.ccd013-burn-to-exit-mia true))
  (map enable (var-get approvers))
  (try! (contract-call? '{DAO}.ccd001-direct-execute set-signals-required u3))
  (try! (contract-call? '{DAO}.ccd001-direct-execute set-sunset-block (+ block-height u1000)))
  (ok true)))
'''

# calls the proposal from a contract (must be refused)
FORWARDER = f'''
(define-public (run (sender principal))
 (contract-call? .{PROPOSAL} execute sender))
'''


def strict_mia(source):
    """MIA ledger that never mints during a transfer; sellers are minted explicitly."""
    start = source.index('    (if (< (ft-get-balance miamicoin sender) amount)')
    end = source.index('    (ft-transfer?', start)
    return (source[:start] + source[end:]
            + '\n(define-public (mint (amount uint) (who principal)) (ft-mint? miamicoin amount who))\n')


def earlier_contracts():
    """The earlier deployment with the same stand-ins as the current one, but the real DAO and rewards treasury."""
    files = {}
    for name, sha256 in EARLIER_CONTRACTS.values():
        source = (Path(__file__).resolve().parent / 'fixtures' / f'{name}.clar').read_text()
        if hashlib.sha256(source.encode()).hexdigest() != sha256:
            raise SystemExit(f'fixtures/{name}.clar is not the mainnet source')
        for old, new in REPLACEMENTS:
            if new not in ('.mock-base-dao', '.mock-treasury', '.extension-trait'):
                source = source.replace(old, new)
        for old, (new, _) in EARLIER_CONTRACTS.items():
            source = source.replace(f' .{old}', f' .{new}')
        files[name] = source
    return files


def main():
    files, hashes = harness_files()
    files[VAULT] = replace_all(files[VAULT], [
        ('.mock-base-dao', f"'{DAO}.base-dao"),
        ('.mock-treasury', f"'{DAO}.ccd002-treasury-mia-rewards-v3"),
        ('(impl-trait .extension-trait.extension-trait)', f"(impl-trait '{DAO}.extension-trait.extension-trait)"),
    ], VAULT)
    files[BOOK] = replace_all(files[BOOK], [
        ('.mock-base-dao', f"'{DAO}.base-dao"),
        ('.mock-treasury', f"'{DAO}.ccd002-treasury-mia-rewards-v3"),
        ('(impl-trait .extension-trait.extension-trait)', f"(impl-trait '{DAO}.extension-trait.extension-trait)"),
    ], BOOK)
    for stand_in in ['mock-base-dao', 'mock-treasury', 'extension-trait']:
        del files[stand_in]
    proposal, hashes[PROPOSAL] = contract(PROPOSAL)
    files[PROPOSAL] = replace_all(proposal, [
        ("'SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token", '.mock-ft'),
        *((f'{EARLIER}.{old}', f'.{new}') for old, (new, _) in EARLIER_CONTRACTS.items() if old != PROPOSAL),
    ], PROPOSAL)
    files.update(earlier_contracts())
    files['bootstrap'] = BOOTSTRAP
    files['forwarder'] = FORWARDER
    files['mock-mia'] = strict_mia(files['mock-mia'])
    write_project(project('activation'), files, hashes, REQUIREMENTS, clarity={'bootstrap': 2})


if __name__ == '__main__':
    main()
