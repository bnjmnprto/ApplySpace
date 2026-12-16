# Remaining signing and release steps

Current artifacts are local engineering previews, ad-hoc signed. An Apple Development certificate is not a Developer ID Application identity. Public distribution remains blocked.

1. The account holder must supply an active Apple Developer membership, team access, registered identifiers and a Developer ID Application certificate/private key through a secure local signing setup.
2. Rebuild all nested Mach-O components with reviewed hardened-runtime entitlements and sign inside-out using the authorized identity. Preserve the Node/Python license notices. Never insert credentials into source or logs.
3. Verify signatures, upload through Apple's notary service using an authorized Keychain profile, inspect results, staple and validate tickets, and rebuild/verify final DMG hashes. No upload has been performed.
4. Test the downloaded, quarantined package on a clean supported Mac: Gatekeeper acceptance, drag-install, first launch, setup, offline Demo, imported documents, backup/update/restore and uninstall. Do not remove quarantine or disable security as a substitute.
5. Complete independent privacy, accessibility, dependency licensing and product-name review. Obtain explicit owner approval before publishing any repository or artifact.

Verified host: Apple silicon, macOS 26.6.2. Deployment target is not proof of older macOS or Intel compatibility.
