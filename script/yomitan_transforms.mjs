// Reads Yomitan's ext/js/language/ja/japanese-transforms.js on stdin and
// writes its conditions and transforms as the JSON daidai loads: each
// condition's name, isDictionaryForm and subConditions, and each transform's
// name, description and rules. The i18n translations are left out.
//
//   node script/yomitan_transforms.mjs < japanese-transforms.js
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(0, 'utf8')
    .replace(/^import .*$/m, '')
    .replace(/^export const /gm, 'const ');

const rule = (type) => (inflected, deinflected, conditionsIn, conditionsOut) =>
    ({type, conditionsIn, conditionsOut, inflected, deinflected});
const context = {suffixInflection: rule('suffix'), wholeWordInflection: rule('wholeWord')};
const {conditions, transforms} = vm.runInNewContext(`${source}\njapaneseTransforms`, context);

const json = {
    conditions: Object.fromEntries(Object.entries(conditions).map(([id, condition]) => [id, {
        name: condition.name,
        isDictionaryForm: condition.isDictionaryForm,
        subConditions: condition.subConditions ?? null,
    }])),
    transforms: Object.fromEntries(Object.entries(transforms).map(([id, transform]) => [id, {
        name: transform.name,
        description: transform.description ?? null,
        rules: transform.rules,
    }])),
};
process.stdout.write(`${JSON.stringify(json, null, 2)}\n`);
