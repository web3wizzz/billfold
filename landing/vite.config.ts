import { defineConfig, loadEnv, type Plugin } from "vite";
import react from "@vitejs/plugin-react";

function seoAssets(siteUrl: string): Plugin {
  return {
    name: "billfold-landing-seo-assets",
    transformIndexHtml(html) {
      return html.replaceAll("__BILLFOLD_SITE_URL__", siteUrl);
    },
    generateBundle() {
      this.emitFile({
        type: "asset",
        fileName: "robots.txt",
        source: `User-agent: *\nAllow: /\nSitemap: ${siteUrl}/sitemap.xml\n`,
      });
      this.emitFile({
        type: "asset",
        fileName: "sitemap.xml",
        source: `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>${siteUrl}/</loc></url></urlset>\n`,
      });
    },
  };
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), "VITE_");
  const siteUrl = new URL(env.VITE_SITE_URL || "https://billfold.example").origin;

  return {
    plugins: [react(), seoAssets(siteUrl)],
    server: { port: 5174 },
  };
});
