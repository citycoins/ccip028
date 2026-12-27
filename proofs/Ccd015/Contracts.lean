import Clarity
import Clarity.Auto

/-! The deployed sources, read when Lean compiles this file: the book, the MIA v2 token and the DAO core that it calls. -/
namespace Ccd015
open Clarity

clarity_contract Book from "contracts/ccd015-redemption-book-mia-stx.clar" at "SP000000000000000000002Q6VF78.ccd015-redemption-book-mia-stx" version 7
clarity_contract Mia from "mainnet/SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2.clar" at "SP1H1733V5MZ3SZ9XRW9FKYGEZT0JDGEB8Y634C7R.miamicoin-token-v2" version 1
clarity_contract Dao from "mainnet/SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao.clar" at "SP8A9HZ3PKST0S42VM9523Z9NV42SZ026V4K39WH.base-dao" version 1
clarity_world world := [Book, Mia, Dao]

end Ccd015
