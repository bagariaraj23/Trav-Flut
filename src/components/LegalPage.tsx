import type { LegalSection } from "@/lib/legal";
import { LEGAL_UPDATED } from "@/lib/legal";

export default function LegalPage({
  kicker,
  title,
  lede,
  sections,
  otherHref,
  otherLabel,
}: {
  kicker: string;
  title: string;
  lede: string;
  sections: LegalSection[];
  otherHref: string;
  otherLabel: string;
}) {
  return (
    <div className="min-h-screen bg-cream text-ink">
      <header className="border-b border-ink/5">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-5 py-4 sm:px-8">
          <a href="/" className="flex items-center">
            <img src="/tripthread-logo.svg" alt="TripThrd" className="h-8 w-auto" />
          </a>
          <a href="/" className="text-sm font-medium text-ink-soft hover:text-ink">
            Back
          </a>
        </div>
      </header>
      <main className="mx-auto max-w-2xl px-5 py-14 sm:px-8">
        <p className="text-sm font-medium uppercase tracking-[0.18em] text-accent">
          {kicker}
        </p>
        <h1 className="mt-3 font-display text-5xl tracking-tight">{title}</h1>
        <p className="mt-4 text-base leading-relaxed text-ink-soft">
          {LEGAL_UPDATED}. {lede}
        </p>
        <div className="mt-10 space-y-8">
          {sections.map((section) => (
            <section key={section.title}>
              <h2 className="font-display text-2xl tracking-tight">{section.title}</h2>
              <div className="mt-2 space-y-3 text-base leading-relaxed text-ink-soft">
                {section.paragraphs.map((paragraph) => (
                  <p key={paragraph}>{paragraph}</p>
                ))}
              </div>
            </section>
          ))}
        </div>
        <p className="mt-12 text-sm text-ink-soft">
          <a href={otherHref} className="font-medium text-ink underline-offset-4 hover:underline">
            {otherLabel}
          </a>
          {" · "}
          <a href="/support" className="font-medium text-ink underline-offset-4 hover:underline">
            Support
          </a>
        </p>
      </main>
    </div>
  );
}
