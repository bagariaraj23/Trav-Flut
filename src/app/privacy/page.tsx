import LegalPage from "@/components/LegalPage";
import { privacySections } from "@/lib/legal";

export const metadata = {
  title: "Privacy · TripThrd",
  description: "What TripThrd keeps, and who can see it.",
};

export default function PrivacyPage() {
  return (
    <LegalPage
      kicker="Privacy"
      title="What TripThrd keeps, and who can see it"
      lede="TripThrd is a travel social app for trips, threads, posts, and chat."
      sections={privacySections}
      otherHref="/terms"
      otherLabel="Terms"
    />
  );
}
