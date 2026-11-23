import { LOCALES, LOCALE_TAGS, localePath } from "./locales";

/** The page in every language, by hreflang, and "x-default" for the root: the layout's links and the sitemap's. */
export const LANGUAGE_ALTERNATES: Record<string, string> = {
  ...Object.fromEntries(LOCALES.map((locale) => [LOCALE_TAGS[locale], localePath(locale)])),
  "x-default": "/",
};
