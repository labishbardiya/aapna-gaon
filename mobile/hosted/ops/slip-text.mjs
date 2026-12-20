import {z} from 'zod';

// Keep roll identifiers as strings, including leading zeroes. Never persist
// arbitrary OCR metadata, extra fields or items with no matching source.
const fields=z.object({
  houseText:z.string().regex(/^[0-9]{1,6}$/).optional(),
  epicText:z.string().regex(/^(?:[A-Z]{3}[0-9]{7}|RJ\/[0-9]{2}\/[0-9]{3}\/[0-9]{6})$/).optional(),
  sexText:z.enum(['M','F']).optional(),
  relationship:z.enum(['father','husband']).optional(),
  relationText:z.string().trim().min(2).max(80).regex(/^[ऀ-ॿ ]+$/u).optional(),
});
export function slipText(record){
  const text=fields.parse(record);
  if(Boolean(text.relationText)!==Boolean(text.relationship))throw Error('Incomplete relationship');
  for(const k of ['epic','house','sex','relation']){
    if(text[k+'Text'] && !record[k])throw Error('Missing roll field');
  }
  return text;
}
