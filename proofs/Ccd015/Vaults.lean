import Ccd015.Contracts

/-!
The deployed sources around the book: the swap vault and the developer pay of this repository, and the mainnet contracts that they call: sBTC, the Jing market and its RFQ desk, the oracles
(DIA, and Pyth Lazer with its decoder) and the rewards treasury. The router, and the pools that it calls, stay unknown contracts.
-/
namespace Ccd015
open Clarity

clarity_contract Vault from "contracts/ccd016-swap-vault-mia-v2.clar" at "SP000000000000000000002Q6VF78.ccd016-swap-vault-mia-v2" version 7
clarity_contract DevPay from "contracts/ccd015-dev-pay-mia.clar" at "SP000000000000000000002Q6VF78.ccd015-dev-pay-mia" version 7
clarity_contract Sbtc from "mainnet/SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token.clar" at "SM3VDXK3WZZSA84XXFKAFAF15NNZX32CTSG82JFQ4.sbtc-token" version 3
clarity_contract Market from "mainnet/SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5.clar" at "SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.markets-sbtc-stx-jing-v6-5" version 5
clarity_contract Dia from "mainnet/SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle.clar" at "SP1G48FZ4Y7JY8G2Z0N51QTCYGBQ6F4J43J77BQC0.dia-oracle" version 3
clarity_contract Rfq from "mainnet/SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.rfq-sbtc-stx-jing-v2-3.clar" at "SPV9K21TBFAK4KNRJXF5DFP8N7W46G4V9RCJDC22.rfq-sbtc-stx-jing-v2-3" version 5
clarity_contract Rewards from "mainnet/SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3.clar" at "SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.ccd002-treasury-mia-rewards-v3" version 2
clarity_contract Lazer from "mainnet/SPMV5HDZ4EMB8XY7HAYT3XW0DF7DZ4E8XEG2J1T8.pyth-lazer-oracle.clar" at "SPMV5HDZ4EMB8XY7HAYT3XW0DF7DZ4E8XEG2J1T8.pyth-lazer-oracle" version 5
clarity_contract Decoder from "mainnet/SPMV5HDZ4EMB8XY7HAYT3XW0DF7DZ4E8XEG2J1T8.pyth-lazer-decoder-v1.clar" at "SPMV5HDZ4EMB8XY7HAYT3XW0DF7DZ4E8XEG2J1T8.pyth-lazer-decoder-v1" version 5
-- The book with its token and DAO, and all of these.
clarity_world all := [Book, Mia, Dao, Vault, DevPay, Sbtc, Market, Dia, Rfq, Rewards, Lazer, Decoder]

/-- Those around the book, with any other contracts. What is proved about the book next to unknown contracts holds next to these. -/
def around (o : World) : World := Vault.contract :: DevPay.contract :: Sbtc.contract :: Market.contract :: Dia.contract :: Rfq.contract :: Rewards.contract :: Lazer.contract :: Decoder.contract :: o
theorem all_eq (o : World) : world ++ around o = all ++ o := rfl

abbrev vault : Principal := Vault.contract.id
abbrev sbtc : Principal := Sbtc.contract.id
abbrev market : Principal := Market.contract.id
abbrev rewards : Principal := Rewards.contract.id
end Ccd015
