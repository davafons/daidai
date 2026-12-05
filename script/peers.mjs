// Deinflects each line of stdin with Yomitan's LanguageTransformer and its
// Japanese transforms, and with 10ten Japanese Reader's deinflect, as fetched
// by `rake references:compare` from their pinned commits. Prints one JSON line
// per surface: [surface, yomitan, tenten], each engine's answer a list of
// [term, classes] for the terms it reaches in a dictionary class. Classes are
// coarse (v1, v5, vk, vs, vz, adj-i), the vocabulary the engines share, and
// null for a term that would match any dictionary entry (the surface itself).
//
//   bun script/peers.mjs tmp/peers/yomitan-<commit> tmp/peers/tenten-<commit> < surfaces.txt
//
// Bun runs 10ten's TypeScript (const enums included) without a build.
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';

const [yomitanDir, tentenDir] = process.argv.slice(2).map((dir) => resolve(dir));
const {LanguageTransformer} = await import(`${yomitanDir}/ext/js/language/language-transformer.js`);
const {japaneseTransforms} = await import(`${yomitanDir}/ext/js/language/ja/japanese-transforms.js`);
const {deinflect, WordType} = await import(`${tentenDir}/deinflect.ts`);

const CLASSES = ['v1', 'v5', 'vk', 'vs', 'vz', 'adj-i'];

const transformer = new LanguageTransformer();
transformer.addDescriptor(japaneseTransforms);
const yomitanFlags = CLASSES.map((name) => [name, transformer.getConditionFlagsFromPartsOfSpeech([name])]);

// Yomitan's Translator keeps a deinflection when its conditions share a flag
// with the entry's part of speech, or when it has no conditions at all.
function yomitan(surface) {
    const reached = new Map();
    for (const {text, conditions} of transformer.transform(surface)) {
        const classes = conditions === 0 ? null : yomitanFlags.filter(([, flags]) => conditions & flags).map(([name]) => name);
        if (classes !== null && classes.length === 0) { continue; }
        add(reached, text, classes);
    }
    return [...reached];
}

// 10ten's word search keeps a candidate whose type bits match a sense: ichidan
// v1*, godan v5*, i-adjective adj-i*, kuru vk, suru vs-i or vs-s, special
// suru vs-s or vz, and a noun before する vs.
const TENTEN_CLASSES = [
    [WordType.IchidanVerb, ['v1']],
    [WordType.GodanVerb, ['v5']],
    [WordType.IAdj, ['adj-i']],
    [WordType.KuruVerb, ['vk']],
    [WordType.SuruVerb, ['vs']],
    [WordType.SpecialSuruVerb, ['vs', 'vz']],
    [WordType.NounVS, ['vs']],
];

function tenten(surface) {
    const reached = new Map();
    for (const {word, type, reasonChains} of deinflect(surface)) {
        const classes = reasonChains.length === 0 && word === surface ? null : TENTEN_CLASSES.filter(([bit]) => type & bit).flatMap(([, names]) => names);
        if (classes !== null && classes.length === 0) { continue; }
        add(reached, word, classes);
    }
    return [...reached];
}

function add(reached, term, classes) {
    if (reached.has(term) && reached.get(term) === null) { return; }
    reached.set(term, classes === null ? null : [...new Set([...(reached.get(term) ?? []), ...classes])]);
}

const out = [];
for (const surface of readFileSync(0, 'utf8').split('\n')) {
    if (surface === '') { continue; }
    out.push(JSON.stringify([surface, yomitan(surface), tenten(surface)]));
}
process.stdout.write(`${out.join('\n')}\n`);
