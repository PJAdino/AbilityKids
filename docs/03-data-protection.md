# AbilityKids — Kenya Data Protection Findings

Checked: 2026-11-30 · **This is an engineering summary, not legal advice.** Have a Kenyan data protection practitioner review it before any real child's data is collected.

## Sources

- Data Protection Act, No. 24 of 2019 — https://new.kenyalaw.org/akn/ke/act/2019/24
- ODPC, *Guidance Notes for Processing Children's Data* (2025, adopted 6 Nov 2025) — https://www.odpc.go.ke/wp-content/uploads/2025/11/ODPC-–-Guidance-Note-for-Processing-Childrens-Data.pdf (read in full)
- Data Protection (Registration of Data Controllers and Data Processors) Regulations 2021 (LN 265/2021) — https://new.kenyalaw.org/akn/ke/act/ln/2021/265/eng@2022-12-31
- ODPC Guidance Note for the Education Sector (Dec 2023) — https://www.odpc.go.ke/wp-content/uploads/2024/02/ODPC-Guidance-Note-for-the-Education-Sector.pdf (not yet read in full)
- ODPC guidance index (includes the DPIA guidance note) — https://www.odpc.go.ke/guidelines/

## 1. What the law and guidance require, and what we do about it

Section numbers below refer to the ODPC children's guidance note unless marked "Act".

| Requirement | Source | Design response |
|-------------|--------|-----------------|
| A child is anyone under 18. Processing a child's data is prohibited without **verifiable, informed parental/guardian consent** | Act s.33; Guidance §9.2 | Consent screen before registration; `consents` table records the notice version and time |
| Before consent, tell the parent: who the controller is, the purpose of each processing operation, the types of data, any **automated decision-making**, and any third-party sharing | §9.2 (a)–(e) | Privacy notice must name the controller, list the exact fields (design §5.2) and say: "The app adjusts difficulty automatically using fixed rules; you can turn this off" (`auto_adapt`) |
| Consent can't be forced and must be **easy to withdraw, by the same means it was given** | §9.2 | In-app "Delete account / withdraw consent" (design §5.3) |
| **Verify** that the person consenting is the parent/guardian, proportionately. Email verification is a listed method | §9.3, §9.5 | Email verification code + adult/guardian attestation. Proportionate because we collect no sensitive data. Confirm with the lawyer |
| **Age verification** mechanism, proportionate and privacy-preserving | §9.4 | Parent confirms they are 18+; child age is stored as a range only |
| **Data minimisation.** The guidance's own example says a children's learning platform doesn't need the child's full name | §7.3 | Nickname (≤ 30 chars), age range, avatar from a fixed set. No DOB, no photo, no diagnosis, no location |
| **Sensitive data** (health, disability, etc.) needs explicit consent and extra safeguards | §11.1 | No diagnosis or condition field. Preferences are framed as presentation choices, not health information. *Ask the lawyer whether accessibility preferences could be treated as health data.* |
| **No profiling for direct marketing; no direct marketing to children** | Reg. 13 General Regs; §7.2, §9.6 | No ads, no marketing, no analytics or ad SDKs. Attempt data used only for the parent's dashboard and in-app adaptation |
| **Purpose limitation.** New uses need new consent | §7.2, §10.3(b) | Notice versioning; a material change forces re-consent at next login |
| **Retention schedule**; delete or anonymise when no longer needed | §7.5, §10.2 | Deletion of a child or account purges within 30 days. Proposal: delete accounts inactive for 24 months after an email warning |
| Parent exercises access, rectification and deletion rights on the child's behalf | §9.6 | Edit profile, data export, deletion |
| Security: encryption, pseudonymisation, role-based access, **MFA and strong passwords for systems holding children's data**, regular audits | §10.1 | Design §9. MFA on cloud and DB admin access |
| **DPIA** before processing; the guidance treats children's data as warranting one, and age/consent mechanisms must themselves be DPIA-assessed | §7.7(j), §9.1(v), §9.5, §12 | Write a DPIA before the pilot (template from the ODPC DPIA guidance note) |
| **Register with the ODPC** as a controller/processor. The guidance says this applies to entities processing children's data | §13; Registration Regs 2021 | Register before the pilot. The usual small-business exemption shouldn't be relied on for a children's product |
| Data Protection Officer or committee | §10.5(c) | Name one person responsible, even informally at first |
| **Breach**: notify the ODPC within **72 hours**; notify parents | Checklist 11.2–11.3; §10.6 | One-page breach response plan before the pilot |
| Vet and contract with data processors (hosting, email provider) | Checklist 9.1–9.2 | Data processing agreements with the cloud host and email sender |
| **Cross-border transfer** must meet the Act's s.48 conditions | §11.1(g); Act s.48 | See §4 below |
| Child-friendly, transparent privacy notice | Checklist 8.1 | Short parent notice + a simple picture explanation |

## 2. Before day 5 (build-time items)

- Consent screen, consent record, notice version
- Email verification
- Nickname/age-range-only profile
- No sensitive fields, no third-party SDKs
- Deletion + export
- Scoped access, hashed passwords, encrypted transport
- Logs without personal data

## 3. Before the pilot (non-code, you)

1. Decide the **data controller** (the legal entity).
2. **Register with the ODPC.**
3. **DPIA**, using the ODPC DPIA guidance note.
4. **Privacy notice** (parent-facing), reviewed by a lawyer.
5. **Retention schedule** and **breach response plan** (one page each).
6. **Data processing agreements** with the hosting and email providers.
7. Name a responsible person (DPO role).

## 4. Hosting and cross-border transfer

Hosting outside Kenya (e.g. AWS has no Kenyan region; the nearest is Cape Town) counts as a cross-border transfer under Act s.48. The transfer conditions must be met and documented. Options:

- **Host in Kenya** with a local cloud or data-centre provider. Simplest legally; check that managed PostgreSQL and backups are available.
- **Host abroad** with documented s.48 safeguards (contractual clauses, an adequacy assessment). Confirm with the lawyer.

For the day-5 demo, which uses **test data only**, any host is fine. Choose the pilot host as part of the DPIA.

## 5. Not yet verified

- Full text of Act s.33 and s.48, read directly.
- The ODPC DPIA guidance note: whether the DPIA must be **submitted** to the ODPC or only kept on file.
- The education-sector guidance note in full (an app for pre-schoolers may fall under "e-learning solutions").
- Current ODPC registration fees and category for a small entity processing children's data.
