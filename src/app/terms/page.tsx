import LegalPage from "@/components/LegalPage";
import { termsSections } from "@/lib/legal";

export const metadata = {
  title: "Terms · TripThrd",
  description: "The rules for using TripThrd.",
};

export default function TermsPage() {
  return (
    <LegalPage
      kicker="Terms"
      title="The rules for using TripThrd"
      lede="Creating an account means you agree to these rules."
      sections={termsSections}
      otherHref="/privacy"
      otherLabel="Privacy"
    />
  );
}
