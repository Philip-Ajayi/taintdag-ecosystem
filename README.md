# TaintDAG — Deterministic Engineering Specification & Progress-Draw Escrow Engine

TaintDAG models construction and industrial engineering work packages (structural slabs, columns, girders, MEP chillers, electrical switchgear) as a persistent Directed Acyclic Graph (`avl.Tree`) on **Gno.land**, backed by plaintext fixed-point Go physics equations (`/p/taintmath`), `O(1)` upstream epoch invalidation (`/r/taintdag`), and automated `ugnot` milestone progress-draw locks (`/r/taintescrow`).

---

## 🚀 Live Demo & Cloud Deployment (Render)

TaintDAG includes an all-in-one Docker configuration that boots a local `gnodev` chain, imports test credentials, deploys Gno realms, seeds a 4-node multi-trade building graph with a 2.5 GNOT milestone escrow, and serves the Next.js Web Studio automatically.

- **Live Production URL:** [https://taintdag-ecosystem.onrender.com](https://taintdag-ecosystem.onrender.com)
- **One-Click Deploy to Render:** Connect this repository as a Web Service on Render with **Runtime: Docker**, and it will build and spin up fully initialized in minutes.

---

## What It Solves

1. **Zero Silent Spec Drift:** When a structural engineer updates slab thickness or shear capacity (`PublishUpstreamAddendum`), `TaintDAG` bumps `SpecEpoch` in `O(1)` gas regardless of how many downstream subcontractors subscribe. Field teams browsing the web UI or `gnoweb` immediately see client-computed lazy taint alerts at zero gas cost.
2. **Atomic Cone Verification & Cumulative Conservation:** Before steel cutting or draw release, `VerifyAndAdvance` walks the bounded upward DAG cone (`<= 128` nodes, `<= 256` edges), verifies every upstream epoch and adapter attestation, checks overflow-safe fixed-point constraints (`CeilMulDivInt64` + aggregate sibling load totals), and either advances atomically to `APPROVED` or writes a quantified `CHANGE_ORDER_HOLD` dossier without corrupting partial edge state.
3. **Economically Enforced Escrow (`r/taintescrow`):** Milestone draws locked in `ugnot` refuse release whenever the bound work package is `DRAFT` or `CHANGE_ORDER_HOLD`, supporting independent arbiter split awards (`0–10000 bps`).
4. **Confidentiality via Off-Chain AES-256-GCM + `ParamDigest`:** Proprietary engineering dimensions can stay off-chain inside AES-256-GCM vaults while anchoring byte-identical SHA-256 commitments (`TAINTDAG_V1`) on Gno.land.

---

## End-to-End Workflow

1. **Extract & Hash Locally:** Drop a `.ifc` (ISO 16739-1 STEP) or `.csv` schedule into `taintctl extract` or the browser BIM dropzone.
2. **Deploy / Register:** Register work packages and dependency edges in `r/taintdag`, then approve root nodes via `ApproveRootNode`.
3. **Fund Draw:** Lock milestone `ugnot` funds in `r/taintescrow` via `CreateDrawEscrow`.
4. **Upstream Addendum (`O(1)`):** A Lead PE calls `PublishUpstreamAddendum` -> `SpecEpoch++`.
5. **Verify or Hold:** Downstream calls `VerifyAndAdvance` -> passes & unlocks `ReleaseApprovedDraw`, or isolates the exact failing constraint inside a `HoldDossier`.
6. **Reclaim Storage:** Call `MarkHistoryResolved` + `ScavengeResolvedHistory` to prune settled entries in `O(k)` gas.

---

## Repository Cloning & Prerequisites

```bash
git clone https://github.com/Philip-Ajayi/taintdag-ecosystem.git taintdag-ecosystem
cd taintdag-ecosystem
```

Required tools (for local bare-metal workflow):

- **Go 1.22+** + **Gno toolchain** (`gno`, `gnokey`, `gnodev` from `github.com/gnolang/gno`)
- **Node.js 20+**
- **Docker** (optional, for containerized local execution)

---

## Local Development Options

### Option A: Running via Docker Compose (Recommended)

Spin up the complete self-contained stack (chain + Realms + Studio) locally:

```bash
docker compose up --build
```

Open [http://localhost:3000](http://localhost:3000).

### Option B: Local Bare-Metal (`gnodev` + CLI + Next.js Studio)

1. **Run all Gno tests, Go CLI tests, and frontend tests:**

   ```bash
   make test-all
   ```

2. **Start local `gnodev` chain (Terminal 1):**

   ```bash
   gnodev
   ```

3. **Deploy all `/p/` and `/r/` realms and seed multi-trade demo data (Terminal 2):**

   ```bash
   ./scripts/deploy-local.sh
   ./scripts/seed-local.sh
   ```

4. **Launch the interactive web studio (Terminal 3):**

   ```bash
   cd web && npm install && npm run dev
   ```

   Open [http://localhost:3000](http://localhost:3000), click **Connect Signer**, and sign in with **Local `gnodev` `test1`**, **In-Browser Burner**, or **Adena Wallet**.

---

## Deploying to Gno.land Onyx Testnet (`onyx-1`)

1. Create or choose your funded key in `gnokey` and claim faucet GNOT at [https://faucet.gno.land](https://faucet.gno.land):

   ```bash
   gnokey add my_pe_key
   gnokey list
   ```

2. Rewrite module paths to your `g1...` address (or registered namereg):

   ```bash
   ./scripts/set-namespace.sh <your-g1-address>
   ```

3. Deploy all pure packages and stateful realms in dependency order:

   ```bash
   export GNO_KEY_NAME=my_pe_key
   export GNO_NAMESPACE=<your-g1-address>
   ./scripts/deploy-onyx.sh
   ```

4. Audit deployed on-chain source hashes via `vm/qfile`:

   ```bash
   GNO_RPC_URL=https://rpc.onyx.testnets.gno.land:443 ./scripts/verify-qfile.sh
   ```
