import { build } from 'esbuild';
import { gzipSync } from 'fflate';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
const limits = {'*':[14009,5349],'{findAllAspects}':[6903,2690],'{findPatterns}':[8650,3303]};
for (const dir of process.argv.includes('--main') ? ['../..', '.'] : ['.'])
  for (const spec of ['*', '{findAllAspects}', '{findPatterns}']) {
    const {
      outputFiles: [o],
    } = await build({
      stdin: {
        contents: `export ${spec} from 'celestine/aspects'`,
        resolveDir: fileURLToPath(new URL(dir, import.meta.url)),
      },
      logLevel: 'silent',
      format: 'esm',
      platform: 'neutral',
      minify: true,
      bundle: true,
      write: false,
    });
    const min=o.contents.length, gzip=gzipSync(o.contents,{level:9,mtime:0}).length;
    console.log(dir==='.'?'rewrite':'main',spec,min,gzip);
    if(dir==='.'){
     assert.ok(min<=limits[spec][0] && gzip<=limits[spec][1],'Aspects consumer exceeds its size budget');
     const m=await import('data:text/javascript;base64,'+Buffer.from(o.contents).toString('base64'));
     if(m.findAllAspects)assert.equal(m.findAllAspects([{name:'A',longitude:0},{name:'B',longitude:90}])[0].type,'square');
     if(m.findPatterns)assert.deepEqual(m.findPatterns([]),[]);
    }
    assert.ok(!o.text.includes('440250710'),'planetary coefficients entered Aspects');
  }
