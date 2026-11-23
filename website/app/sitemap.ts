import type { MetadataRoute } from "next";
import { LANGUAGE_ALTERNATES } from "@/lib/i18n/alternates";
import { LOCALES, localePath } from "@/lib/i18n/locales";
import { SITE_URL } from "@/lib/links";

/** The URL as the page's own links write it: the root without a trailing slash. */
const absolute = (path: string) => (path === "/" ? SITE_URL : `${SITE_URL}${path}`);

/**
 * The page in each language, each listing the others as the page's hreflang
 * links do. No lastModified: a build date would change on every deploy, not
 * when the page does.
 */
export default function sitemap(): MetadataRoute.Sitemap {
  const languages = Object.fromEntries(
    Object.entries(LANGUAGE_ALTERNATES).map(([tag, path]) => [tag, absolute(path)]),
  );
  return LOCALES.map((locale) => ({ url: absolute(localePath(locale)), alternates: { languages } }));
}
