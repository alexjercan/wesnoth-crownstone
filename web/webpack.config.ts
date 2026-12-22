// Build the Crownstone player website.
//
// Two compilers run in order:
// 1. "renderer" bundles src/site/render.tsx for Node into .cache/render.cjs.
// 2. "client" bundles src/client/main.ts and the CSS for the browser. Its
//    SitePlugin then runs the renderer and emits every page and image.
//
// Options (pass with --env):
//   base=/path/            URL path of the site root, ending in / (default /)
//   wesnothData=DIR        Wesnoth data directory (default: wesnoth --data-path)
//   refreshCredits=FILE    rebuild data/wesnoth-credits.csv from Wesnoth's copyrights.csv
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import MiniCssExtractPlugin from "mini-css-extract-plugin";
import webpack from "webpack";
import type { Configuration as DevServerConfiguration } from "webpack-dev-server";
import type { RenderOptions, RenderResult } from "./src/site/render.tsx";

const WEB = import.meta.dirname;
const ROOT = path.resolve(WEB, "..");
const DIST = path.join(WEB, "dist");
const CACHE = path.join(WEB, ".cache");
const RENDERER = path.join(CACHE, "render.cjs");
const MEDIA = path.join(ROOT, "clanker/media");

interface Env {
    base?: string;
    wesnothData?: string;
    refreshCredits?: string;
}

const tsRule: webpack.RuleSetRule = {
    test: /\.tsx?$/,
    loader: "ts-loader",
    exclude: /node_modules/,
    // Type errors come from `npm run typecheck`, so the build only strips types.
    options: { transpileOnly: true, compilerOptions: { noEmit: false, allowImportingTsExtensions: false } },
};

const resolve: webpack.ResolveOptions = {
    extensions: [".ts", ".tsx", ".js"],
    extensionAlias: { ".ts": [".ts"], ".tsx": [".tsx"] },
};

class SitePlugin {
    options: Omit<RenderOptions, "assets">;

    constructor(options: Omit<RenderOptions, "assets">) {
        this.options = options;
    }

    apply(compiler: webpack.Compiler): void {
        const { RawSource } = compiler.webpack.sources;
        compiler.hooks.thisCompilation.tap("SitePlugin", (compilation) => {
            compilation.hooks.processAssets.tap(
                // Run after the hashed file names are final.
                { name: "SitePlugin", stage: compiler.webpack.Compilation.PROCESS_ASSETS_STAGE_OPTIMIZE_INLINE },
                () => {
                    const files = [...(compilation.entrypoints.get("site")?.getFiles() ?? [])];
                    const font = compilation.getAssets().find((asset) => /fonts\/montaga-latin\./.test(asset.name));
                    const script = files.find((file) => file.endsWith(".js"));
                    const style = files.find((file) => file.endsWith(".css"));
                    if (!script || !style || !font) {
                        compilation.errors.push(new compiler.webpack.WebpackError("SitePlugin: missing the client script, style or font"));
                        return;
                    }
                    const require = createRequire(import.meta.url);
                    delete require.cache[RENDERER];
                    let result: RenderResult;
                    try {
                        const { render } = require(RENDERER) as { render: (options: RenderOptions) => RenderResult };
                        result = render({ ...this.options, assets: { script, style, font: font.name } });
                    } catch (error) {
                        const failure = new compiler.webpack.WebpackError(`SitePlugin: ${(error as Error).message}`);
                        failure.stack = (error as Error).stack;
                        compilation.errors.push(failure);
                        return;
                    }
                    for (const [target, html] of result.pages) {
                        compilation.emitAsset(target, new RawSource(html));
                    }
                    for (const [target, source] of result.files) {
                        compilation.emitAsset(target, new RawSource(fs.readFileSync(source)));
                    }
                    // Rebuild in watch mode when game data or the handbook changes.
                    for (const source of result.inputs) compilation.fileDependencies.add(source);
                },
            );
        });
        // The demo videos stay in clanker/media. Link them into a disk build.
        compiler.hooks.afterEmit.tap("SitePlugin", () => {
            // The dev server keeps the site in memory and serves the videos itself.
            if (process.env.WEBPACK_SERVE) return;
            const link = path.join(DIST, "media");
            if (!fs.existsSync(link)) fs.symlinkSync(path.relative(DIST, MEDIA), link);
        });
    }
}

export default (env: Env, argv: { mode?: string }): webpack.Configuration[] => {
    const mode = argv.mode === "development" ? "development" : "production";
    const base = env.base ?? "/";
    if (!base.startsWith("/") || !base.endsWith("/")) throw new Error("--env base must start and end with /");

    const renderer: webpack.Configuration = {
        name: "renderer",
        mode,
        target: "node",
        entry: "./src/site/render.tsx",
        output: { path: CACHE, filename: "render.cjs", library: { type: "commonjs2" }, clean: true },
        resolve,
        module: { rules: [tsRule] },
        optimization: { minimize: false },
        devtool: false,
    };

    const client: webpack.Configuration & { devServer: DevServerConfiguration } = {
        name: "client",
        dependencies: ["renderer"],
        mode,
        target: "web",
        entry: { site: "./src/client/main.ts" },
        output: {
            path: DIST,
            publicPath: base,
            filename: "assets/[name].[contenthash:8].js",
            // The dev server serves from memory. Its clean step must not
            // delete the built site in dist/ on disk.
            clean: process.env.WEBPACK_SERVE ? false : { keep: /^media$/ },
        },
        resolve,
        module: {
            rules: [
                tsRule,
                { test: /\.css$/, use: [MiniCssExtractPlugin.loader, "css-loader"] },
                { test: /\.woff2$/, type: "asset/resource", generator: { filename: "assets/fonts/[name].[contenthash:8][ext]" } },
            ],
        },
        plugins: [
            new MiniCssExtractPlugin({ filename: "assets/[name].[contenthash:8].css" }),
            new SitePlugin({ root: ROOT, base, wesnothData: env.wesnothData, refreshCredits: env.refreshCredits }),
        ],
        // Keep the pages readable. The HTML minifier drops quotes and end tags.
        optimization: { minimizeOptions: { html: false } },
        devtool: mode === "development" ? "source-map" : false,
        devServer: {
            host: "127.0.0.1",
            port: 8000,
            static: [{ directory: MEDIA, publicPath: base + "media", watch: false }],
            // The client compiler loads the renderer from disk.
            devMiddleware: { writeToDisk: (file: string) => file.startsWith(CACHE) },
            hot: false,
            liveReload: true,
        },
        performance: { hints: false },
    };

    return [renderer, client];
};
