// promote-official-addresses.cjs
// Fill process for official-deployed-addresses.json (SPEC-2026-0118 R2 / SPEC-2026-0137).
//
// Format /2: the CreateX six-pack lives once under catalog.contracts. Promoting a network
// either (a) seeds the shared catalog from deployed-addresses.json on first declare, or
// (b) asserts the source addresses match the catalog and adds the network row.
//
//   node scripts/promote-official-addresses.cjs --network sepolia --chain-id 11155111
//       ... prints the diff it would apply, writes nothing
//
//   node scripts/promote-official-addresses.cjs --network sepolia --chain-id 11155111 --declare
//       ... applies it
//
// Flags:
//   --network <name>      key in deployed-addresses.json and in the official file (required)
//   --chain-id <id>       chain id for a network not already in the official file
//   --declare             actually write (the human declaration)
//   --explorer <url>      explorer base url for a new network
//   --from <path>         source file (default deployed-addresses.json)
//   --note "<text>"       note recorded on the network
//   --declared-in <ref>   set declaredIn (default README.md#official-createx-catalog)

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.join(__dirname, '..');
const OFFICIAL_FILE = path.join(ROOT_DIR, 'official-deployed-addresses.json');

const FORMAT_V2 = 'bloxchain-official-addresses/2';
/** Current official CreateX remint (SPEC-2026-0198). Prior createx-v1 is archived, not replaced in place. */
const CATALOG_ID = 'createx-v1.1.0';
const CATALOG_LABEL = 'CreateX same-address catalog v1.1.0';
const CATALOG_SPEC = 'SPEC-2026-0198';

const CATALOG_PROMOTABLE = {
  EngineBlox: { kind: 'library', linkTime: true },
  SecureOwnableDefinitions: { kind: 'definition-library', linkTime: true },
  RuntimeRBACDefinitions: { kind: 'definition-library', linkTime: true },
  GuardControllerDefinitions: { kind: 'definition-library', linkTime: true },
  BasicAccount: { kind: 'template' },
  BasicFactory: { kind: 'factory' },
};

const LOCAL_CHAINS = new Set([1337, 31337]);
/** EIP-7825 per-tx cap — shared catalog BasicFactory.gas default (SPEC-2026-0202 F3). */
const EIP7825_MAX_TX_GAS = 16_777_216;

function argValue(flag, fallback = null) {
  const index = process.argv.indexOf(flag);
  return index === -1 ? fallback : process.argv[index + 1] ?? fallback;
}

function fail(message) {
  console.error(`❌ ${message}`);
  process.exit(1);
}

function isAddress(value) {
  return typeof value === 'string' && /^0x[0-9a-fA-F]{40}$/.test(value);
}

function readSourceAddresses(sourceNetwork) {
  const out = {};
  for (const [contractName, meta] of Object.entries(CATALOG_PROMOTABLE)) {
    const entry = sourceNetwork[contractName];
    const address = entry && (typeof entry === 'string' ? entry : entry.address);
    if (!address) continue;
    if (!isAddress(address)) {
      fail(`${contractName}: ${JSON.stringify(address)} is not an address`);
    }
    out[contractName] = { address: address.toLowerCase(), meta };
  }
  return out;
}

function main() {
  const networkName = argValue('--network');
  const declare = process.argv.includes('--declare');
  const sourcePath = path.resolve(ROOT_DIR, argValue('--from', 'deployed-addresses.json'));
  const chainIdArg = argValue('--chain-id');
  const explorer = argValue('--explorer');
  const note = argValue('--note');
  const declaredIn = argValue('--declared-in', 'README.md#official-createx-catalog');

  if (!networkName) fail('--network <name> is required');
  if (!fs.existsSync(sourcePath)) {
    fail(
      `source file not found: ${path.relative(ROOT_DIR, sourcePath)}. Deploy the CreateX catalog first, or pass --from <path>.`
    );
  }

  const source = JSON.parse(fs.readFileSync(sourcePath, 'utf8'));
  const sourceNetwork = source[networkName];
  if (!sourceNetwork) {
    fail(
      `network "${networkName}" is not in ${path.relative(ROOT_DIR, sourcePath)}. Present: ${Object.keys(source).join(', ') || '(none)'}`
    );
  }

  const official = JSON.parse(fs.readFileSync(OFFICIAL_FILE, 'utf8'));
  if (official._format !== FORMAT_V2) {
    fail(
      `${path.basename(OFFICIAL_FILE)} is ${JSON.stringify(official._format)}; this promoter writes ${FORMAT_V2} only. Migrate the file first.`
    );
  }

  const existing = official.networks[networkName];
  let chainId;
  if (existing) {
    if (chainIdArg !== null && Number(chainIdArg) !== existing.chainId) {
      fail(
        `--chain-id ${chainIdArg} does not match existing chainId ${existing.chainId} for network "${networkName}"`
      );
    }
    chainId = existing.chainId;
  } else {
    chainId = chainIdArg === null ? null : Number(chainIdArg);
  }
  if (!Number.isInteger(chainId) || chainId <= 0) {
    fail(`--chain-id <id> is required for a network not already in the official file`);
  }
  if (LOCAL_CHAINS.has(chainId)) {
    fail(
      `chain ${chainId} is a local or lab chain. This file publishes official deployments only; lab addresses stay in ${path.basename(sourcePath)}.`
    );
  }

  const sourceAddrs = readSourceAddresses(sourceNetwork);
  const missingCatalog = Object.keys(CATALOG_PROMOTABLE).filter((name) => !sourceAddrs[name]);
  if (missingCatalog.length > 0) {
    fail(
      `${networkName} is missing ${missingCatalog.join(', ')} in ${path.basename(sourcePath)}. ` +
        `Every catalog contract must be present before the network is added: ${Object.keys(CATALOG_PROMOTABLE).join(', ')}.`
    );
  }

  if (!official.catalog) {
    official.catalog = {
      id: CATALOG_ID,
      label: CATALOG_LABEL,
      spec: CATALOG_SPEC,
      deployer: '0xa8088ad31bcd1459d12ae6355119d3f4bf37d751',
      notes: 'Official Platform mint is BasicFactory → BasicAccount. Engine VERSION 1.1.0.',
      contracts: {},
    };
  }
  const changes = [];
  // Remint cutover: keep createx-v1 (or any prior current) under archivedCatalogs; seed a fresh current catalog.
  if (official.catalog.id && official.catalog.id !== CATALOG_ID) {
    const priorId = official.catalog.id;
    if (!official.archivedCatalogs || typeof official.archivedCatalogs !== 'object') {
      official.archivedCatalogs = {};
    }
    if (official.archivedCatalogs[priorId]) {
      fail(
        `cannot archive ${priorId}: archivedCatalogs.${priorId} already exists. Resolve the dual-catalog file by hand.`,
      );
    }
    official.archivedCatalogs[priorId] = {
      ...official.catalog,
      status: 'archived',
      archivedAt: new Date().toISOString().slice(0, 10),
      notes: `${official.catalog.notes || ''} Archived when declaring ${CATALOG_ID}.`.trim(),
    };
    changes.push(`archivedCatalogs.${priorId}: archived prior current catalog`);
    official.catalog = {
      id: CATALOG_ID,
      label: CATALOG_LABEL,
      spec: CATALOG_SPEC,
      deployer: '0xa8088ad31bcd1459d12ae6355119d3f4bf37d751',
      notes:
        'Official Platform mint is BasicFactory → BasicAccount. Engine VERSION 1.1.0. Prior createx-v1 lives under archivedCatalogs.',
      contracts: {},
    };
    changes.push(`catalog.id: ${priorId} -> ${CATALOG_ID}`);
  }
  if (official.catalog.id !== CATALOG_ID) {
    fail(`catalog.id must be ${CATALOG_ID} (got ${JSON.stringify(official.catalog.id)})`);
  }

  const catalogContracts = official.catalog.contracts ?? (official.catalog.contracts = {});

  // Seed or verify shared catalog.
  for (const [name, { address, meta }] of Object.entries(sourceAddrs)) {
    const current = catalogContracts[name];
    const currentAddress = current && current.address ? current.address.toLowerCase() : null;
    if (!currentAddress) {
      catalogContracts[name] = {
        address,
        kind: meta.kind,
        artifact: `artifacts/${name}.json`,
        ...(meta.linkTime ? { linkTime: true } : {}),
      };
      if (name === 'BasicAccount') {
        catalogContracts[name].initializersDisabled = true;
        catalogContracts[name].linkedLibraries = [
          'EngineBlox',
          'SecureOwnableDefinitions',
          'RuntimeRBACDefinitions',
          'GuardControllerDefinitions',
        ];
      }
      if (name === 'BasicFactory') {
        // Shared catalog stays at the EIP-7825 cap. Raised-tx-gas figures go on the
        // network overlay below (SPEC-2026-0202 F3) — never seed catalog.maxTxGas from
        // a Glamsterdam mint or validateFactoryGas fails on the shared row.
        catalogContracts[name].cloneTarget = 'BasicAccount';
        catalogContracts[name].gas = {
          cloneBloxObserved: null,
          sendWithGasLimit: EIP7825_MAX_TX_GAS,
          maxTxGas: EIP7825_MAX_TX_GAS,
          notes:
            'EIP-7825 cap-era catalog default (2^24). Raised-tx-gas nets set networks.<name>.gas.BasicFactory (SPEC-2026-0202 F3).',
        };
      }
      changes.push(`catalog.${name}: ${address}`);
    } else if (currentAddress !== address) {
      fail(
        `same-address gate failed: ${name} on ${networkName} is ${address} but catalog has ${currentAddress}. CreateX catalog must match across networks.`
      );
    }
  }

  const mintGas = sourceNetwork.BasicFactory?.gas || sourceNetwork.BasicFactory?.sanityMint || {};
  const observedGas =
    mintGas.cloneBloxDeterministicObserved ??
    mintGas.gasUsed ??
    sourceNetwork.BasicFactory?.sanityMint?.gasUsed ??
    null;
  // Raised overlay requires an explicit send limit from the deploy source — never invent
  // one from observedGas alone (SPEC-2026-0202 F3 / promoter review).
  const explicitSent =
    mintGas.sentWithGasLimit ?? sourceNetwork.BasicFactory?.sanityMint?.sentWithGasLimit ?? null;
  const observedImpliesRaised =
    typeof observedGas === 'number' && observedGas >= EIP7825_MAX_TX_GAS;
  const explicitRaised =
    typeof explicitSent === 'number' &&
    Number.isSafeInteger(explicitSent) &&
    explicitSent > EIP7825_MAX_TX_GAS;

  if (observedImpliesRaised && !explicitRaised) {
    fail(
      `${networkName}: BasicFactory observed gas (${observedGas}) is at/above EIP-7825 2^24, ` +
        `but sentWithGasLimit is missing or still capped (${JSON.stringify(explicitSent)}). ` +
        `Set an explicit raised sentWithGasLimit in the deploy source before promoting a ` +
        `raised-gas network overlay (SPEC-2026-0202 F3).`
    );
  }

  // Shallow-copy so dry-run cannot mutate the in-memory networks row before --declare.
  const target = existing
    ? { ...existing }
    : {
        chainId,
        status: 'official',
        catalog: CATALOG_ID,
        explorer: explorer ?? null,
        declaredIn: declaredIn,
        mirroredAt: new Date().toISOString().slice(0, 10),
        notes: note ?? 'CreateX same-address catalog.',
      };
  if (explorer) target.explorer = explorer;
  if (note) target.notes = note;
  if (!existing) {
    changes.push(`networks.${networkName}: add chain ${chainId}`);
  } else {
    if (existing.status !== 'official') {
      target.status = 'official';
      changes.push(`networks.${networkName}: status -> official`);
    }
    if (existing.catalog !== CATALOG_ID) {
      changes.push(
        `networks.${networkName}: catalog ${JSON.stringify(existing.catalog)} -> ${CATALOG_ID}`
      );
    }
  }
  target.catalog = CATALOG_ID;
  target.declaredIn = declaredIn;
  target.mirroredAt = new Date().toISOString().slice(0, 10);
  if (!target.notes) target.notes = note ?? `CreateX catalog ${CATALOG_ID}.`;

  if (explicitRaised) {
    const sendWithGasLimit = explicitSent;
    if (typeof observedGas === 'number' && !(observedGas < sendWithGasLimit)) {
      fail(
        `${networkName}: BasicFactory sentWithGasLimit (${sendWithGasLimit}) must be strictly ` +
          `greater than observed gas (${observedGas}) for a raised-gas overlay.`
      );
    }
    const maxTxGas = Math.max(sendWithGasLimit, EIP7825_MAX_TX_GAS);
    target.gas = {
      ...(target.gas && typeof target.gas === 'object' ? target.gas : {}),
      BasicFactory: {
        cloneBloxObserved: typeof observedGas === 'number' ? observedGas : null,
        sendWithGasLimit,
        maxTxGas,
        notes:
          'Raised-tx-gas network overlay (send/max above EIP-7825 2^24). Shared catalog.contracts.BasicFactory.gas stays at the cap (SPEC-2026-0202 F3).',
      },
    };
    changes.push(
      `networks.${networkName}.gas.BasicFactory: send ${sendWithGasLimit} / maxTxGas ${maxTxGas}`
    );
  }

  // Strip any accidental per-network copies of catalog contracts.
  if (target.contracts) {
    for (const name of Object.keys(CATALOG_PROMOTABLE)) {
      if (target.contracts[name]) {
        delete target.contracts[name];
        changes.push(`networks.${networkName}.contracts.${name}: removed (lives in catalog)`);
      }
    }
    if (Object.keys(target.contracts).length === 0) delete target.contracts;
  }

  if (changes.length === 0 && existing) {
    console.log(`✅ nothing to promote: ${networkName} already matches catalog + network row`);
    return;
  }

  console.log(`\n${networkName} (chain ${chainId}) from ${path.relative(ROOT_DIR, sourcePath)}:`);
  for (const change of changes) console.log(`   ${change}`);

  const stillPending = Object.keys(CATALOG_PROMOTABLE).filter(
    (name) => !catalogContracts[name] || !catalogContracts[name].address
  );
  if (stillPending.length > 0) {
    console.log(`\n⏳ catalog still pending after this promotion: ${stillPending.join(', ')}`);
  }

  if (!declare) {
    console.log(
      '\n🔒 Nothing written. "Official" is a human release decision: verify every address on the explorer / Sourcify, then re-run with --declare.'
    );
    return;
  }

  official.networks[networkName] = target;
  official.updated = new Date().toISOString().slice(0, 10);
  official._format = FORMAT_V2;
  fs.writeFileSync(OFFICIAL_FILE, `${JSON.stringify(official, null, 2)}\n`);

  console.log(`\n✅ ${path.basename(OFFICIAL_FILE)} updated.`);
  console.log('   Next: npm run validate:official-addresses -- --require-official ' + networkName);
  console.log('   and keep README.md#official-createx-catalog in sync (one address table + network list).');
}

main();
