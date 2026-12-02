// Comprueba que cada Cloud Function declara en `secrets` todos los secretos
// que usa, directamente o a través de los helpers a los que llama, y que nadie
// lee process.env.X fuera de config/secretos.ts.
//
// Uso: npm run check:secretos            (falla si falta alguno)
//      node scripts/comprobar_secretos.js --json   (mapa función → secretos)
const path = require("path");
const dir = path.join(__dirname, "..");
const PERMITIDAS = /^(GCLOUD_PROJECT|GCP_PROJECT|FIREBASE_CONFIG|FUNCTIONS_EMULATOR)$/;
const params = new Set();
const lecturasEnv = [];
const ts = require(path.join(dir, "node_modules/typescript"));
const cfg = ts.getParsedCommandLineOfConfigFile(path.join(dir, "tsconfig.json"), {}, { ...ts.sys, onUnRecoverableConfigFileDiagnostic: () => {} });
const prog = ts.createProgram(cfg.fileNames, cfg.options);
const chk = prog.getTypeChecker();
const SEC_PARAMS = new Map(); // nombre variable TS -> nombre secreto (defineSecret)
const declUses = new Map(); // decl node -> {env:Set, refs:Set<decl>}
function rootDecl(sym) {
  if (!sym) return null;
  if (sym.flags & ts.SymbolFlags.Alias) sym = chk.getAliasedSymbol(sym);
  const d = sym.declarations && sym.declarations[0];
  if (!d) return null;
  if (d.getSourceFile().isDeclarationFile) return null;
  return importDinamico(d) || d;
}
// `const { x } = await import("./modulo")`: x apunta a la exportación del módulo.
function importDinamico(d) {
  if (!ts.isBindingElement(d) || !ts.isObjectBindingPattern(d.parent)) return null;
  const vd = d.parent.parent;
  let init = vd && ts.isVariableDeclaration(vd) ? vd.initializer : null;
  if (init && ts.isAwaitExpression(init)) init = init.expression;
  if (!init || !ts.isCallExpression(init) || init.expression.kind !== ts.SyntaxKind.ImportKeyword) return null;
  const arg = init.arguments[0];
  const mod = arg && chk.getSymbolAtLocation(arg);
  const nombre = (d.propertyName || d.name).getText();
  const exp = mod && chk.getExportsOfModule(mod).find((e) => e.name === nombre);
  return exp ? rootDecl(exp) : null;
}
function keyOf(d) {
  // normaliza a la declaración de nivel superior
  let n = d;
  while (n.parent && !ts.isSourceFile(n.parent)) n = n.parent;
  return n;
}
const info = new Map();
function get(k) { if (!info.has(k)) info.set(k, { env: new Set(), refs: new Set(), name: null, file: k.getSourceFile().fileName }); return info.get(k); }
for (const sf of prog.getSourceFiles()) {
  if (sf.isDeclarationFile || !sf.fileName.includes("/src/")) continue;
  const visit = (n) => {
    if (ts.isPropertyAccessExpression(n) && n.expression.getText() === "process.env") {
      get(keyOf(n)).env.add(n.name.text);
      if (!PERMITIDAS.test(n.name.text)) {
        lecturasEnv.push(`${path.relative(dir, sf.fileName)}:${sf.getLineAndCharacterOfPosition(n.getStart()).line + 1} process.env.${n.name.text}`);
      }
    }
    if (ts.isCallExpression(n) && /^define(Secret|String|Int|Boolean)$/.test(n.expression.getText()) && n.arguments[0] && ts.isStringLiteral(n.arguments[0])) {
      // registrar como "env" del propio decl
      get(keyOf(n)).env.add(n.arguments[0].text);
      if (n.expression.getText() !== "defineSecret") params.add(n.arguments[0].text);
    }
    if (ts.isStringLiteral(n) && n.parent && ts.isArrayLiteralExpression(n.parent) && n.parent.parent && ts.isPropertyAssignment(n.parent.parent) && n.parent.parent.name.getText() === "secrets") {
      get(keyOf(n)).declared = get(keyOf(n)).declared || new Set();
      get(keyOf(n)).declared.add(n.text);
    }
    if (ts.isIdentifier(n) && n.parent && ts.isArrayLiteralExpression(n.parent) && n.parent.parent && ts.isPropertyAssignment(n.parent.parent) && n.parent.parent.name.getText() === "secrets") {
      const d = rootDecl(chk.getSymbolAtLocation(n));
      get(keyOf(n)).declaredRefs = get(keyOf(n)).declaredRefs || new Set();
      if (d) get(keyOf(n)).declaredRefs.add(keyOf(d));
    }
    if (ts.isIdentifier(n)) {
      const d = rootDecl(chk.getSymbolAtLocation(n));
      if (d && d.getSourceFile().fileName.includes("/src/")) {
        const k = keyOf(d), me = keyOf(n);
        if (k !== me) get(me).refs.add(k);
      }
    }
    ts.forEachChild(n, visit);
  };
  ts.forEachChild(sf, visit);
}
function closure(k, seen = new Set()) {
  if (seen.has(k)) return new Set();
  seen.add(k);
  const r = new Set(get(k).env);
  for (const x of get(k).refs) for (const e of closure(x, seen)) r.add(e);
  return r;
}
// Funciones exportadas: export const X = onCall/onRequest/onDocument*/onSchedule/...
const out = [];
for (const [k, v] of info) {
  if (!ts.isVariableStatement(k)) continue;
  if (!k.modifiers?.some(m => m.kind === ts.SyntaxKind.ExportKeyword)) continue;
  for (const d of k.declarationList.declarations) {
    const init = d.initializer;
    if (!init || !ts.isCallExpression(init)) continue;
    const fn = init.expression.getText();
    if (!/^(on[A-Z]\w*|functions\.)/.test(fn)) continue;
    const decl = new Set(v.declared || []);
    for (const r of v.declaredRefs || []) for (const e of get(r).env) decl.add(e);
    const usa = [...closure(k)].filter(e => !PERMITIDAS.test(e) && !params.has(e));
    out.push({ fn: d.name.getText(), tipo: fn, file: path.relative(dir, v.file), line: k.getSourceFile().getLineAndCharacterOfPosition(k.getStart()).line + 1, usa: usa.sort(), declara: [...decl].sort() });
  }
}
out.sort((a, b) => a.fn.localeCompare(b.fn));
if (process.argv.includes("--json")) {
  console.log(JSON.stringify(out, null, 1));
  process.exit(0);
}
let errores = 0;
for (const l of lecturasEnv) { errores++; console.error(`✘ ${l}: usa config/secretos.ts (defineSecret/defineString)`); }
for (const f of out) {
  const falta = f.usa.filter((e) => !f.declara.includes(e));
  if (falta.length) { errores++; console.error(`✘ ${f.fn} (${f.file}:${f.line}) usa sin declarar: ${falta.join(", ")}`); }
}
if (errores) process.exit(1);
console.log(`✔ ${out.length} funciones: todas declaran los secretos que usan`);
