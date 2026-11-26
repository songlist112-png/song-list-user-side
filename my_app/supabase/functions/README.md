# Edge Function development

These functions use Deno, independently of the Flutter app.

Install the Deno CLI and the recommended `denoland.vscode-deno` extension in
VS Code or Antigravity IDE. Reload the editor after installation. Workspace
settings enable Deno only for this folder, whether you open the repository root
or `my_app`.

From this directory, run:

```sh
deno task check
deno task lint
deno task fmt:check
deno task test
```

Tests use Node.js 22.18+ with mocked Google and Supabase requests. They do not
perform real purchases or deploy the function. The checked-in Deno lockfile pins
the Node compatibility type dependencies used during type checking.

Runtime secrets remain in Supabase configuration; never commit service-account
credentials or purchase tokens.

See the [official Deno editor setup](https://docs.deno.com/runtime/reference/vscode/).
