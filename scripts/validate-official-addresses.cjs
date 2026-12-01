// validate-official-addresses.cjs
// Executable schema for official-deployed-addresses.json (SPEC-2026-0118 R2 / SPEC-2026-0137).
//
//   node scripts/validate-official-addresses.cjs
//   node scripts/validate-official-addresses.cjs --network sepolia
//   node scripts/validate-official-addresses.cjs --require-official sepolia
//
// Format: shared catalog.contracts + networks that reference the catalog id.

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.join(__dirname, '..');
const FILE = path.join(ROOT_DIR, 'official-deployed-addresses.json');
const LAB_FILE = 'deployed-addresses.json';

const EXPECTED_FORMAT = 'bloxchain-official-addresses/2';

/** Shared CreateX catalog must carry these official mint rows. */
const CATALOG_REQUIRED = [
  'EngineBlox',
  'SecureOwnableDefinitions',
  'RuntimeRBACDefinitions',
  'GuardControllerDefinitions',
  'BasicAccount',
  'BasicFactory',
];

const KINDS = new Set(['library', 'definition-library', 'template', 'factory']);
// Teaching samples under contracts/examples/: never catalogued (SPEC-2026-0196).
const EXAMPLE_CONTRACTS = new Set(['CopyBlox', 'TestAccount', 'AccountBlox']);
const STATUSES = new Set(['official', 'pending-declaration', 'deprecated']);

const errors = [];
const warnings = [];

function error(where, message) {
  errors.push(`${where}: ${message}`);
}

function warn(where, message) {
  warnings.push(`${where}: ${message}`);
}

function argValue(flag) {
  const index = process.argv.indexOf(flag);
  return index === -1 ? null : process.argv[index + 1] ?? null;
}

function isAddress(value) {
  return typeof value === 'string' && /^0x[0-9a-fA-F]{40}$/.test(value);
}

function isIsoDate(value) {
  return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value);
}

function validateFactoryGas(where, row, contractName) {
  if (!row.gas || typeof row.gas.maxTxGas !== 'number') {
    error(where, `a factory row must declare gas.maxTxGas (EIP-7825 per-tx cap for the network)`);
    return;
  }
  const { cloneBloxObserved, sendWithGasLimit, maxTxGas } = row.gas;
  const isPositiveSafeInteger = (value) => Number.isSafeInteger(value) && value > 0;

  if (!isPositiveSafeInteger(maxTxGas)) {
    error(where, `gas.maxTxGas must be a positive safe integer (got ${JSON.stringify(maxTxGas)})`);
  }
  if (cloneBloxObserved === null || cloneBloxObserved === undefined) {
    warn(
      where,
      'gas.cloneBloxObserved is null — fill from a real receipt after first mint (promoter seeds null)'
    );
  } else if (!isPositiveSafeInteger(cloneBloxObserved)) {
    error(
      where,
      `gas.cloneBloxObserved must be a positive safe integer or null (got ${JSON.stringify(cloneBloxObserved)})`
    );
  } else if (isPositiveSafeInteger(maxTxGas) && !(cloneBloxObserved < maxTxGas)) {
    // Polygon DET can exceed 2^24 on that chain; warn rather than fail when observed >= max.
    if (contractName === 'BasicFactory' && cloneBloxObserved >= maxTxGas) {
      warn(
        where,
        `gas.cloneBloxObserved (${cloneBloxObserved}) is not strictly less than gas.maxTxGas (${maxTxGas}); some L2s need a higher send limit than the EIP-7825 L1 cap.`
      );
    } else {
      error(
        where,
        `gas.cloneBloxObserved (${cloneBloxObserved}) must be strictly less than gas.maxTxGas (${maxTxGas})`
      );
    }
  }
  if (!isPositiveSafeInteger(sendWithGasLimit)) {
    error(
      where,
      `gas.sendWithGasLimit must be a positive safe integer (got ${JSON.stringify(sendWithGasLimit)})`
    );
  } else if (isPositiveSafeInteger(maxTxGas) && sendWithGasLimit > maxTxGas && contractName !== 'BasicFactory') {
    error(where, `gas.sendWithGasLimit (${sendWithGasLimit}) exceeds gas.maxTxGas (${maxTxGas})`);
  }
}

function validateContract(where, contractName, row) {
  if (!row || typeof row !== 'object') {
    error(where, 'must be an object');
    return { declared: false };
  }

  if (!KINDS.has(row.kind)) {
    error(where, `kind must be one of ${[...KINDS].join(', ')} (got ${JSON.stringify(row.kind)})`);
  }

  // Reject examples before the pending early-return so a null-address example row
  // cannot hide behind pending-declaration (SPEC-2026-0196).
  if (EXAMPLE_CONTRACTS.has(contractName)) {
    error(
      where,
      `${contractName} is an example under contracts/examples/ and is never catalogued; developers self-deploy it`
    );
  }

  const pending = row.status === 'pending-declaration' || row.address === null;

  if (pending) {
    if (row.address !== null) {
      error(where, 'a pending row must have "address": null, not a guessed address');
    }
    if (row.status !== 'pending-declaration') {
      error(where, 'a row with a null address must set "status": "pending-declaration"');
    }
    return { declared: false };
  }

  if (!isAddress(row.address)) {
    error(where, `address must be a 0x-prefixed 20-byte hex string (got ${JSON.stringify(row.address)})`);
    return { declared: false };
  }
  if (row.address !== row.address.toLowerCase()) {
    warn(where, 'address is not lowercase; keep one casing so string comparison is safe');
  }
  if (row.address === `0x${'0'.repeat(40)}`) {
    error(where, 'address is the zero address');
  }

  if (row.artifact !== undefined && typeof row.artifact !== 'string') {
    error(where, 'artifact must be a path string when present');
  }

  if (contractName === 'BasicAccount') {
    if (row.initializersDisabled !== true) {
      error(
        where,
        'BasicAccount must set initializersDisabled: true (the constructor calls _disableInitializers; on-chain initialized() stays false)'
      );
    }
    if (row.initialized === true) {
      error(
        where,
        'BasicAccount must not set initialized: true; that flag means initialize() has run'
      );
    }
  }

  if (contractName === 'BasicFactory') {
    validateFactoryGas(where, row, contractName);
  }

  return { declared: true };
}

function validateCatalog(data) {
  if (!data.catalog || typeof data.catalog !== 'object') {
    error('catalog', 'must be present for format /2 (shared CreateX address book)');
    return { pending: CATALOG_REQUIRED.slice() };
  }
  if (typeof data.catalog.id !== 'string' || !data.catalog.id) {
    error('catalog.id', 'must be a non-empty string');
  }
  if (!data.catalog.contracts || typeof data.catalog.contracts !== 'object') {
    error('catalog.contracts', 'must be an object');
    return { pending: CATALOG_REQUIRED.slice() };
  }

  const pending = [];
  for (const name of CATALOG_REQUIRED) {
    if (!(name in data.catalog.contracts)) {
      error('catalog.contracts', `missing required contract row: ${name}`);
      pending.push(name);
      continue;
    }
    const { declared } = validateContract(
      `catalog.contracts.${name}`,
      name,
      data.catalog.contracts[name]
    );
    if (!declared) pending.push(name);
  }

  for (const name of Object.keys(data.catalog.contracts)) {
    if (!CATALOG_REQUIRED.includes(name)) {
      validateContract(`catalog.contracts.${name}`, name, data.catalog.contracts[name]);
    }
  }

  return { pending };
}

function validateArchivedCatalogs(data) {
  const pendingByCatalog = {};
  if (data.archivedCatalogs === undefined) return pendingByCatalog;
  if (!data.archivedCatalogs || typeof data.archivedCatalogs !== 'object') {
    error('archivedCatalogs', 'must be an object when present');
    return pendingByCatalog;
  }
  for (const [id, archived] of Object.entries(data.archivedCatalogs)) {
    if (!archived || typeof archived !== 'object') {
      error(`archivedCatalogs.${id}`, 'must be an object');
      continue;
    }
    if (archived.id && archived.id !== id) {
      error(`archivedCatalogs.${id}`, `id must match key (got ${JSON.stringify(archived.id)})`);
    }
    if (data.catalog && data.catalog.id === id) {
      error(`archivedCatalogs.${id}`, 'must not reuse the current catalog.id');
    }
    if (!archived.contracts || typeof archived.contracts !== 'object') {
      error(`archivedCatalogs.${id}.contracts`, 'must be an object');
      pendingByCatalog[id] = CATALOG_REQUIRED.slice();
      continue;
    }
    const pending = [];
    for (const name of CATALOG_REQUIRED) {
      if (!(name in archived.contracts)) {
        error(`archivedCatalogs.${id}.contracts`, `missing required contract row: ${name}`);
        pending.push(name);
        continue;
      }
      const { declared } = validateContract(
        `archivedCatalogs.${id}.contracts.${name}`,
        name,
        archived.contracts[name]
      );
      if (!declared) pending.push(name);
    }
    for (const name of Object.keys(archived.contracts)) {
      if (!CATALOG_REQUIRED.includes(name)) {
        validateContract(`archivedCatalogs.${id}.contracts.${name}`, name, archived.contracts[name]);
      }
    }
    pendingByCatalog[id] = pending;
  }
  return pendingByCatalog;
}

function resolveCatalogForNetwork(data, networkCatalogId) {
  if (data.catalog && data.catalog.id === networkCatalogId) {
    return { id: data.catalog.id, contracts: data.catalog.contracts };
  }
  if (
    data.archivedCatalogs &&
    typeof data.archivedCatalogs === 'object' &&
    Object.hasOwn(data.archivedCatalogs, networkCatalogId)
  ) {
    const archived = data.archivedCatalogs[networkCatalogId];
    if (archived && typeof archived === 'object') {
      return { id: networkCatalogId, contracts: archived.contracts };
    }
  }
  return null;
}

function validateNetworkV2(networkName, network, data, seenChainIds) {
  const where = `networks.${networkName}`;
  const currentCatalogId = data.catalog && data.catalog.id;

  if (!network || typeof network !== 'object') {
    error(where, 'must be an object');
    return { pending: [] };
  }

  if (!Number.isInteger(network.chainId) || network.chainId <= 0) {
    error(where, `chainId must be a positive integer (got ${JSON.stringify(network.chainId)})`);
  } else if (seenChainIds.has(network.chainId)) {
    error(where, `chainId ${network.chainId} is already used by ${seenChainIds.get(network.chainId)}`);
  } else {
    seenChainIds.set(network.chainId, networkName);
  }

  if (network.chainId === 1337 || network.chainId === 31337) {
    error(where, `chain ${network.chainId} is a local or lab chain and must not appear in this file`);
  }

  if (!STATUSES.has(network.status)) {
    error(where, `status must be one of ${[...STATUSES].join(', ')} (got ${JSON.stringify(network.status)})`);
  }

  if (network.mirroredAt !== undefined && !isIsoDate(network.mirroredAt)) {
    error(where, 'mirroredAt must be a YYYY-MM-DD date');
  }

  if (network.status === 'official' && !network.declaredIn) {
    error(where, 'an official network must record declaredIn (where a human declared it)');
  }

  const resolved = resolveCatalogForNetwork(data, network.catalog);
  if (!resolved) {
    error(
      where,
      `catalog ${JSON.stringify(network.catalog)} must be current catalog.id (${JSON.stringify(currentCatalogId)}) or a key under archivedCatalogs`,
    );
  }
  const catalogRows =
    resolved && resolved.contracts && typeof resolved.contracts === 'object' ? resolved.contracts : {};

  // Networks must not repeat the shared six-pack under contracts, and must not
  // catalogue example contracts (same policy as developerTools removal).
  if (network.contracts && typeof network.contracts === 'object') {
    for (const name of CATALOG_REQUIRED) {
      if (name in network.contracts) {
        error(
          `${where}.contracts.${name}`,
          'do not repeat shared catalog addresses under the network; put them in catalog.contracts only'
        );
      }
    }
    for (const name of Object.keys(network.contracts)) {
      if (EXAMPLE_CONTRACTS.has(name)) {
        error(
          `${where}.contracts.${name}`,
          `${name} is an example under contracts/examples/ and is never catalogued; developers self-deploy it`
        );
      }
    }
  }

  if (network.legacy) {
    error(where, 'legacy is not part of this format');
  }

  if (network.developerTools !== undefined) {
    error(
      `${where}.developerTools`,
      'developerTools was removed (SPEC-2026-0196); example contracts are never catalogued'
    );
  }

  if (network.gas && typeof network.gas === 'object') {
    const knownKeys = new Set([
      ...Object.keys(catalogRows),
      ...Object.keys(network.contracts ?? {}),
    ]);
    for (const [name, overlay] of Object.entries(network.gas)) {
      if (!knownKeys.has(name)) {
        error(
          `${where}.gas.${name}`,
          'unknown contract key; must match catalog.contracts or network.contracts'
        );
        continue;
      }
      if (!overlay || typeof overlay !== 'object') {
        error(`${where}.gas.${name}`, 'must be an object');
        continue;
      }
      // Known non-factory keys are allowed; validateFactoryGas still checks the shape.
      validateFactoryGas(`${where}.gas.${name}`, { gas: overlay }, name);
    }
  }

  return { pending: [] };
}

function main() {
  if (!fs.existsSync(FILE)) {
    console.error(`❌ ${path.basename(FILE)} not found at repository root`);
    process.exit(1);
  }

  let data;
  try {
    data = JSON.parse(fs.readFileSync(FILE, 'utf8'));
  } catch (e) {
    console.error(`❌ ${path.basename(FILE)} is not valid JSON: ${e.message}`);
    process.exit(1);
  }

  const format = data._format;
  if (format !== EXPECTED_FORMAT) {
    error('_format', `expected ${EXPECTED_FORMAT} (got ${JSON.stringify(format)})`);
  }
  if (!data.declarationPolicy || typeof data.declarationPolicy !== 'object') {
    error('declarationPolicy', 'must be present so the fill process travels with the file');
  }
  if (!data.networks || typeof data.networks !== 'object' || Object.keys(data.networks).length === 0) {
    console.error('❌ networks: must be a non-empty object');
    process.exit(1);
  }

  const onlyNetwork = argValue('--network');
  const requireOfficial = argValue('--require-official');
  const seenChainIds = new Map();
  const pendingByNetwork = {};
  let catalogPending = [];
  let archivedPendingByCatalog = {};

  if (format === EXPECTED_FORMAT) {
    const result = validateCatalog(data);
    catalogPending = result.pending;
    archivedPendingByCatalog = validateArchivedCatalogs(data);
    for (const [networkName, network] of Object.entries(data.networks)) {
      if (onlyNetwork && networkName !== onlyNetwork) continue;
      const { pending } = validateNetworkV2(networkName, network, data, seenChainIds);
      pendingByNetwork[networkName] = pending;
    }
  }

  if (onlyNetwork && !(onlyNetwork in pendingByNetwork)) {
    console.error(`❌ network ${onlyNetwork} is not in ${path.basename(FILE)}`);
    process.exit(1);
  }

  if (requireOfficial) {
    const network = data.networks[requireOfficial];
    if (!network) {
      error(`--require-official ${requireOfficial}`, 'network is not in the file');
    } else if (onlyNetwork && onlyNetwork !== requireOfficial) {
      error(
        `--require-official ${requireOfficial}`,
        `excluded by --network ${onlyNetwork}; omit --network or pass --network ${requireOfficial}`
      );
    } else if (network.status !== 'official') {
      error(`networks.${requireOfficial}`, `status is ${network.status}, expected official`);
    } else if (format === EXPECTED_FORMAT) {
      const resolved = resolveCatalogForNetwork(data, network.catalog);
      const resolvedPending =
        resolved && data.catalog && resolved.id === data.catalog.id
          ? catalogPending
          : archivedPendingByCatalog[network.catalog] ?? [];
      if (resolvedPending.length > 0) {
        error(
          `catalog ${JSON.stringify(network.catalog)}`,
          `still has pending rows: ${resolvedPending.join(', ')}`
        );
      }
      if ((pendingByNetwork[requireOfficial] ?? []).length > 0) {
        error(
          `networks.${requireOfficial}`,
          `still has pending rows: ${pendingByNetwork[requireOfficial].join(', ')}`
        );
      }
    }
  }

  if (format === EXPECTED_FORMAT) {
    const catalogId = (data.catalog && data.catalog.id) || 'catalog';
    if (catalogPending.length === 0) {
      console.log(`✅ catalog ${catalogId}: all ${CATALOG_REQUIRED.length} contracts declared (shared addresses)`);
    } else {
      console.log(
        `⏳ catalog ${catalogId}: ${CATALOG_REQUIRED.length - catalogPending.length}/${CATALOG_REQUIRED.length} declared, pending: ${catalogPending.join(', ')}`
      );
    }
    const archivedCount =
      data.archivedCatalogs && typeof data.archivedCatalogs === 'object'
        ? Object.keys(data.archivedCatalogs).length
        : 0;
    if (archivedCount > 0) {
      console.log(`✅ archivedCatalogs: ${archivedCount} historical catalog(s)`);
      for (const [id, pending] of Object.entries(archivedPendingByCatalog)) {
        if (pending.length > 0) {
          console.log(
            `⏳ archivedCatalogs.${id}: ${CATALOG_REQUIRED.length - pending.length}/${CATALOG_REQUIRED.length} declared, pending: ${pending.join(', ')}`
          );
        }
      }
    }
    console.log(`✅ networks: ${Object.keys(pendingByNetwork).length} supported chain(s) reference a known catalog`);
    for (const networkName of Object.keys(pendingByNetwork)) {
      const network = data.networks[networkName];
      console.log(`   · ${networkName} (chain ${network.chainId}, catalog ${network.catalog})`);
    }
  }

  for (const w of warnings) console.warn(`⚠️  ${w}`);

  if (errors.length > 0) {
    console.error(`\n❌ ${path.basename(FILE)} is invalid:`);
    for (const e of errors) console.error(`   - ${e}`);
    console.error(
      `\nNever hand-write an address you have not verified. Deploy, verify on the explorer, then use scripts/promote-official-addresses.cjs to copy it out of ${LAB_FILE}.`
    );
    process.exit(1);
  }

  console.log(`\n✨ ${path.basename(FILE)} is valid`);
}

main();
