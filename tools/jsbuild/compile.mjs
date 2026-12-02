// Parse original From the Ranks JS files into compact ESTree JSON for the Godot interpreter (scripts/js/interp.gd).
// Node types become small ints (TYPES below, mirrored in interp.gd); locations and raw text are dropped.
import * as acorn from 'acorn'; import fs from 'fs'; import path from 'path';
export const TYPES = ['Program','ExpressionStatement','BlockStatement','EmptyStatement','ReturnStatement','IfStatement','ForStatement',
 'ForOfStatement','ForInStatement','WhileStatement','DoWhileStatement','BreakStatement','ContinueStatement','ThrowStatement','TryStatement',
 'SwitchStatement','LabeledStatement','VariableDeclaration','FunctionDeclaration','Identifier','Literal','TemplateLiteral',
 'TaggedTemplateExpression','ArrayExpression','ObjectExpression','FunctionExpression','ArrowFunctionExpression','UnaryExpression',
 'UpdateExpression','BinaryExpression','LogicalExpression','AssignmentExpression','ConditionalExpression','CallExpression','NewExpression',
 'MemberExpression','ChainExpression','SequenceExpression','ThisExpression','SpreadElement','ObjectPattern','ArrayPattern',
 'AssignmentPattern','RestElement','Property','VariableDeclarator','TemplateElement','CatchClause','SwitchCase','ClassDeclaration','ClassExpression','DebuggerStatement','AwaitExpression','YieldExpression','MetaProperty','ClassBody','MethodDefinition','PropertyDefinition','Super','ImportExpression'];
const TI = Object.fromEntries(TYPES.map((t, i) => [t, i]));
const DROP = new Set(['start','end','loc','range','raw','sourceType']);
function strip(n){
  if (Array.isArray(n)) return n.map(strip);
  if (!n || typeof n !== 'object') return n;
  const o = {};
  for (const k in n){ if (DROP.has(k)) continue; const v = n[k];
    if (k === 'type') { if (!(v in TI)) throw new Error('unknown node type ' + v); o.type = TI[v]; continue; }
    if (k === 'regex') { o.regex = {pattern:v.pattern, flags:v.flags}; continue; }
    if (k === 'value' && n.type === 'Literal' && n.regex) continue;
    if (k === 'value' && n.type === 'TemplateElement') { o.cooked = v.cooked; continue; }
    if (k === 'value' && n.type === 'Literal' && typeof v === 'bigint') { o.value = Number(v); continue; }
    if (v === false && (k === 'computed' || k === 'optional' || k === 'method' || k === 'shorthand' || k === 'async' || k === 'generator' || k === 'tail' || k === 'prefix' || k === 'expression')) continue;
    if (v === null && k !== 'value') continue;
    o[k] = strip(v); }
  return o;
}
if (process.argv[1].endsWith('compile.mjs')) {
  const [srcDir, outDir, ...files] = process.argv.slice(2);
  fs.mkdirSync(outDir, {recursive:true});
  let total = 0;
  for (const f of files){
    const ast = acorn.parse(fs.readFileSync(path.join(srcDir, f), 'utf8'), {ecmaVersion:'latest'});
    const js = JSON.stringify(strip(ast));
    fs.writeFileSync(path.join(outDir, f.replace(/\.js$/, '.json')), js); total += js.length;
  }
  fs.writeFileSync(path.join(outDir, 'manifest.json'), JSON.stringify(files.map(f => f.replace(/\.js$/, '.json'))));
  console.log('compiled', files.length, 'files,', total, 'bytes');
}
