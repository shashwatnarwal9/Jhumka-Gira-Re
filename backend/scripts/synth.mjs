// Synthesizes the Amplify backend into a CDK cloud assembly WITHOUT deploying.
// Validates resource wiring, IAM statements and cross-stack cycles offline (fake account id).
import { execSync } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const out = mkdtempSync(join(tmpdir(), 'jgr-cdk-'));
execSync('npx tsx amplify/backend.ts', {
  stdio: 'inherit',
  env: {
    ...process.env,
    CDK_OUTDIR: out,
    CDK_CONTEXT_JSON: JSON.stringify({
      'amplify-backend-namespace': 'jhumkagirare',
      'amplify-backend-name': 'synthcheck',
      'amplify-backend-type': 'sandbox',
    }),
    CDK_DEFAULT_ACCOUNT: '000000000000',
    CDK_DEFAULT_REGION: 'ap-south-1',
  },
});
console.log(`synth ok: cloud assembly in ${out}`);
