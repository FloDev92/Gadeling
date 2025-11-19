# Gadeling: Homeless Services Network

A Clarity smart contract for the Stacks blockchain that coordinates shelters, resources, and services for homeless populations through decentralized verification, transparent resource allocation, and community-driven governance.

## Overview

Gadeling introduces **Proof-of-Care Tokenomics**, a novel DeFi mechanism that transforms how homeless services are funded, delivered, and verified. Rather than relying on one-time donations with opaque outcomes, the system creates sustainable funding loops where service providers earn governance tokens based on verified service delivery, donors receive impact-weighted yields on their contributions, and clients access services through privacy-preserving tokens that maintain their dignity.

The contract addresses fundamental coordination failures in homeless services: fragmented resource allocation, lack of accountability for service delivery, misaligned incentives between donors and outcomes, and the erosion of client dignity through invasive tracking systems.

## Novel Use Case

### Proof-of-Care Tokenomics

Traditional donation models suffer from several structural problems. Donors give once and have no visibility into outcomes. Service providers have no accountability mechanism beyond self-reporting. Funding flows toward well-marketed organizations rather than high-impact services. Homeless individuals face invasive data collection that treats them as subjects rather than people deserving dignity.

Gadeling restructures these incentives through four interconnected innovations.

**Service Bonds** require providers to stake tokens as commitment to ongoing service delivery. Unlike traditional grants that are spent immediately, bonded capital remains locked while providers deliver services. Providers earn yield only when their services are independently verified, creating continuous accountability rather than periodic reporting. Poor performers lose their bond through slashing, while excellent providers accumulate reputation that attracts more client bookings.

**Impact Multipliers** direct capital toward underserved areas by calculating yield based on regional supply and demand. A donation to a well-served area might earn 3% annual yield, while the same donation to an underserved region with high demand could earn 9%. This creates market-based signals that guide resources to where they're most needed without requiring centralized allocation decisions.

**Dignity-Preserving Access Tokens** allow clients to receive services without exposing personal information on-chain. Clients receive anonymous service tokens that grant access to specific service categories in specific regions. The tokens prove eligibility without revealing identity, health status, or service history. Clients can transfer unused tokens to others, creating peer-to-peer resource sharing networks.

**Resource Futures** enable shelters and service providers to tokenize future capacity. A shelter with 50 beds can list availability for the next 30 days, allowing advance booking that reduces uncertainty for both providers (who can plan staffing and supplies) and clients (who can secure stable housing rather than searching night-to-night). This transforms shelter capacity from a daily scramble into a predictable, plannable resource.

## Technical Architecture

### Contract Structure

The contract follows a modular architecture organized around five core subsystems: provider management, service tokens, capacity futures, donation and yield mechanics, and verification.

**Provider Management** handles the lifecycle of service providers from registration through activation, suspension, and potential deactivation. Each provider maintains a bond that backs their service commitments, with separate tracking for lock periods and pending withdrawals. Providers are indexed both by sequential ID and by principal address, enabling efficient lookups in either direction.

**Service Token System** manages the creation, transfer, and redemption of privacy-preserving access tokens. Tokens specify service type and region without identifying the holder. Only authorized issuers can create tokens, but holders can freely transfer them. Tokens expire after 30 days to prevent hoarding and ensure active circulation.

**Capacity Futures** connect service tokens to actual service delivery through advance booking. Providers list future availability with pricing, clients book slots using their service tokens, and bookings are fulfilled when service is delivered. This layer transforms volatile day-to-day capacity into predictable resource commitments.

**Donation and Yield System** manages donor capital, tracks targeted contributions, calculates impact-weighted yields, and handles withdrawals. Donations can be targeted to specific regions and service types, or left general for protocol-directed allocation. Yield accumulates based on epoch snapshots that capture regional service delivery metrics.

**Verification System** provides the accountability layer that makes Proof-of-Care work. Authorized verifiers confirm service delivery, assign impact scores, and earn rewards for accurate verification. Providers can dispute verifications, triggering governance review. Verifier reputation tracks accuracy over time.

### Data Model

The contract maintains state across multiple interconnected maps.

`providers` stores the core provider record including owner principal, service metadata, capacity and occupancy, bond amount, status, reputation, and activity timestamps. This is the authoritative record for provider state.

`provider-bonds` tracks bond capital separately with lock timing and pending withdrawals. Separating this from the main provider record allows atomic bond operations without touching service metadata.

`service-tokens` maps token IDs to holder, service type, region, timing, and usage status. Tokens are the fundamental unit of service access and flow between clients independent of provider interactions.

`capacity-futures` indexes by provider and date to store slot availability and pricing. This enables temporal queries for availability while supporting efficient updates when bookings are made.

`bookings` connects service tokens to providers for specific dates, tracking fulfillment and cancellation status. This provides the audit trail connecting token usage to service delivery.

`service-records` captures verified service delivery with timestamps, verification status, verifier identity, and impact scores. This feeds into yield calculations and provider reputation.

`donor-accounts` aggregates each donor's activity with running totals, current balance, accumulated yield, targeting preferences, and timing. This provides the basis for yield calculations and withdrawal limits.

`regional-impact` stores supply and demand scores by region and service type, with calculated impact multipliers. This drives the impact-weighted yield system that directs capital to underserved areas.

`governance-balances` tracks governance token holdings for each principal, supporting the eventual transition to community governance.

### Economic Model

The economic system creates aligned incentives across all participants through careful mechanism design.

**Provider Economics**: Providers bond a minimum of 1 STX to register, with the bond locked for 7 days after any withdrawal request. Active providers with verified service delivery earn governance tokens proportional to their impact scores. High-reputation providers attract more bookings and can charge higher prices for capacity futures. The bond serves as skin-in-the-game that backs service commitments.

**Donor Economics**: Donors contribute capital that funds service delivery while earning yield. Base yield is 5% annually, modified by impact multipliers that can reach 3x for underserved regions with high demand. Donors can target specific regions and service types, or leave contributions general. Governance tokens are minted proportional to donation amount, giving donors voice in protocol evolution.

**Client Economics**: Clients receive service tokens for free from authorized issuers (social workers, healthcare providers, outreach teams). Tokens provide access to services without requiring client payment or invasive data collection. Unused tokens can be transferred to peers, creating community resource sharing.

**Verifier Economics**: Verifiers earn 0.01 STX per verification plus governance tokens. Accuracy scores track verifier reliability over time. This creates a decentralized accountability layer that doesn't rely on provider self-reporting.

**Protocol Economics**: The protocol charges a 1% fee on certain operations, accumulating in the treasury for governance-directed allocation. This provides sustainable protocol funding without extracting from service delivery.

### Security Model

The contract implements defense-in-depth security across multiple layers.

**Access Control** uses a hierarchical model with contract owner, authorized verifiers, and provider owners each having specific capabilities. Critical functions check caller authorization before any state changes.

**Economic Security** prevents attacks through minimum bond requirements, lock periods for withdrawals, and slashing for verified misbehavior. The 7-day bond lock period prevents flash-loan attacks on provider reputation.

**Reentrancy Protection** uses the checks-effects-interactions pattern throughout, updating state before external calls.

**Input Validation** verifies all parameters are within expected ranges before processing. Service types must be valid enum values. Amounts must be non-zero and within balances. Regions must be valid codes.

**State Machine Enforcement** ensures providers can only transition through valid states, tokens can only be used once, and bookings can only be fulfilled if not cancelled.

**Self-Dealing Prevention** blocks providers from verifying their own services, ensuring independent accountability.

**Emergency Controls** allow protocol pause to halt all operations if critical vulnerabilities are discovered.

## Core Functions

### Provider Operations

`register-provider` creates a new service provider with specified name, service type, region, capacity, and bond amount. The bond is transferred to the contract and locked. The provider starts in pending status awaiting activation.

`activate-provider` transitions a provider from pending to active status. Only the contract owner can activate providers, though this will transition to governance control. Activation mints initial governance tokens for the provider.

`update-capacity` allows providers to modify their service capacity. New capacity must be at least current occupancy to prevent overbooking.

`increase-bond` adds capital to a provider's bond, strengthening their service commitment and reputation signal.

`request-bond-withdrawal` initiates the withdrawal process for part of a provider's bond. The requested amount enters a 7-day lock period before it can be claimed.

`complete-bond-withdrawal` transfers bond capital back to the provider after the lock period expires.

### Service Token Operations

`issue-service-token` creates a new service token for a client. Only the contract owner or authorized verifiers can issue tokens. The token specifies service type and region without identifying the recipient.

`transfer-service-token` moves a token from one holder to another. The token must be unused and not expired.

### Booking Operations

`create-capacity-future` allows providers to list future availability for specific dates with slot counts and pricing.

`book-service` reserves a service slot using a service token. The token must match the provider's service type. Payment transfers if the slot has a price.

`fulfill-booking` marks a booking as delivered, creating a service record for verification and updating provider statistics.

### Donation Operations

`donate` contributes capital with optional region and service type targeting. Donations mint governance tokens proportional to amount.

`claim-yield` transfers accumulated yield to the donor.

`withdraw-donation` returns donated capital to the donor.

### Verification Operations

`register-verifier` adds a new verifier in inactive status awaiting activation.

`activate-verifier` enables a verifier to begin confirming service delivery.

`verify-service` confirms a service was delivered with an impact score. The verifier must not be the provider. The service record updates with verification status.

`dispute-service` allows providers to challenge a verification, triggering governance review.

### Governance Operations

`transfer-governance-tokens` moves governance tokens between principals.

`update-regional-impact` modifies the supply and demand scores for a region, recalculating the impact multiplier.

### Administrative Operations

`set-protocol-paused` enables or disables all protocol operations for emergency response.

`suspend-provider` moves a provider to suspended status, preventing new bookings.

`advance-epoch` moves to the next epoch for yield calculations.

`withdraw-treasury` transfers protocol fees to a specified recipient.

## Economic Formulas

### Impact Multiplier Calculation

The impact multiplier for a region and service type is calculated from the ratio of demand score to supply score:

```
multiplier = min(demand_score / supply_score * 100, 300)
```

The multiplier is capped at 300 (3x) to prevent extreme concentration. A region with demand score 100 and supply score 50 would have a multiplier of 200 (2x).

### Donor Yield Calculation

Donor yield for an epoch combines base yield with the impact multiplier:

```
base_yield = current_balance * 0.05 / epochs_per_year
region_yield = base_yield * impact_multiplier / 100
```

A donor with 100 STX in a region with 2x multiplier would earn 10% annual yield rather than the base 5%.

### Governance Token Minting

Governance tokens are minted at the following rates:
- Donations: 1 token per 0.1 STX donated
- Provider activation: 100 tokens
- Successful verification: 1 token

This distributes governance power across donors, providers, and verifiers proportional to their contributions.

## Integration Patterns

### For Service Providers

Providers integrate by registering with appropriate bond capital, listing capacity futures for available dates, fulfilling bookings and requesting verification, and building reputation through consistent service delivery.

```clarity
;; Register with 10 STX bond
(contract-call? .gadeling register-provider 
  "Downtown Shelter" 
  u1 ;; SERVICE_SHELTER
  u101 ;; Region code
  u50 ;; 50 bed capacity
  u10000000) ;; 10 STX

;; List availability for next week
(contract-call? .gadeling create-capacity-future
  provider-id
  (+ stacks-block-height u1008) ;; 7 days out
  u50 ;; 50 slots
  u0) ;; Free

;; Fulfill completed booking
(contract-call? .gadeling fulfill-booking booking-id)
```

### For Donors

Donors integrate by making targeted or general donations, monitoring yield accumulation, claiming yield periodically, and participating in governance with accumulated tokens.

```clarity
;; Donate 50 STX to underserved region
(contract-call? .gadeling donate
  u50000000 ;; 50 STX
  u205 ;; Underserved region
  u1) ;; Shelter services

;; Claim accumulated yield
(contract-call? .gadeling claim-yield)

;; Transfer governance tokens
(contract-call? .gadeling transfer-governance-tokens
  u1000
  'SP2GOVERNANCE...)
```

### For Social Service Organizations

Organizations integrate as token issuers, creating service tokens for clients they work with and potentially operating as verifiers for service delivery.

```clarity
;; Issue token to client
(contract-call? .gadeling issue-service-token
  'SP2CLIENT...
  u2 ;; SERVICE_FOOD
  u101) ;; Region

;; Verify service delivery
(contract-call? .gadeling verify-service
  provider-id
  token-id
  u85) ;; Impact score
```

### For Application Developers

Applications can build on Gadeling by reading provider availability, helping clients find and book services, displaying donor impact dashboards, and creating governance interfaces.

```clarity
;; Get provider details
(contract-call? .gadeling get-provider provider-id)

;; Check token validity
(contract-call? .gadeling is-token-valid token-id)

;; Get regional impact data
(contract-call? .gadeling get-regional-impact u101 u1)

;; Get protocol statistics
(contract-call? .gadeling get-protocol-stats)
```

## Governance Roadmap

The contract is designed for progressive decentralization through governance token distribution.

**Phase 1: Foundation** operates with contract owner control while initial providers are vetted and the verification network is established. This prevents gaming during the vulnerable bootstrap period.

**Phase 2: Council** transitions provider activation and regional impact updates to a multi-sig of major stakeholders. Donors, providers, and verifiers with significant token holdings participate.

**Phase 3: Token Governance** implements full on-chain governance where any token holder can propose changes and the community votes. Critical parameters like fee rates, bond minimums, and impact formulas become governable.

**Phase 4: DAO** deploys the governance token as a separate contract with delegation, vote locking, and treasury management. Gadeling becomes one component of a broader homeless services coordination system.

## Ecosystem Impact

### For Homeless Populations

Gadeling improves service access through predictable availability rather than daily scrambles, privacy preservation through anonymous tokens, peer resource sharing through token transfers, and service diversity through the multi-provider marketplace.

### For Service Providers

Providers benefit from sustainable funding through yield-bearing bonds, reputation building through verified service delivery, demand visibility through capacity futures, and reduced administrative burden through automated verification.

### For Donors

Donors receive impact transparency through on-chain verification, capital efficiency through yield generation, targeting precision through regional and service type selection, and governance participation through token accumulation.

### For the Broader Ecosystem

The contract demonstrates that DeFi mechanisms can address social coordination problems beyond pure financial applications. Impact multipliers, service bonds, and dignity-preserving tokens are primitives that could extend to healthcare coordination, education access, disaster response, and other domains where transparency and incentive alignment matter.

## Protocol Constants

The contract defines the following key parameters:

- Minimum provider bond: 1 STX
- Bond lock period: 7 days (1,008 blocks)
- Service token validity: 30 days (4,320 blocks)
- Verification window: 2 days (288 blocks)
- Base yield rate: 5% annual (500 basis points)
- Maximum impact multiplier: 3x (300)
- Protocol fee: 1% (100 basis points)
- Verification reward: 0.01 STX
- Epoch length: 7 days (1,008 blocks)

These parameters are currently fixed but designed for eventual governance control.

## Deployment Considerations

Mainnet deployment should follow a staged rollout:

1. Deploy contract and verify all functions operate correctly
2. Register initial provider cohort with vetted organizations
3. Establish verifier network with social service agencies
4. Begin donor onboarding with clear impact reporting
5. Gradually expand provider registration to broader set
6. Transition governance functions to community control

The contract should be deployed with sufficient STX in the contract address to fund initial verification rewards and yield payments during the bootstrap period.

## Testing Strategy

Comprehensive testing should cover:

- Provider lifecycle from registration through deactivation
- Bond operations including partial withdrawal and lock enforcement
- Service token issuance, transfer, and expiration
- Capacity future creation and booking fulfillment
- Donation targeting and yield calculation
- Verification and dispute resolution
- Access control for all protected functions
- Edge cases around capacity limits and balance checks

Integration testing should verify the complete flow from donation through service delivery and yield claim.

## Future Extensions

The architecture supports several planned extensions:

**Multi-Token Support** would allow donations in multiple SIP-010 tokens beyond STX, with oracle-based conversion for yield calculations.

**Reputation NFTs** would mint soulbound tokens for providers and verifiers that reach reputation milestones, creating portable credentials.

**Cross-Chain Service Tokens** would enable service tokens issued on Stacks to be redeemed with providers on other chains, expanding geographic reach.

**Automated Impact Scoring** would integrate with off-chain data sources to calculate regional demand scores automatically rather than through manual governance updates.

**Insurance Pool** would use a portion of protocol fees to create coverage for providers facing unexpected demand spikes or operational disruptions.
