"use client";

import { useSearchParams } from "next/navigation";
import LandingPage from "./landing/LandingPage";

export default function HomePageContent({
  signedUp,
  loginHref,
  signupHref,
}: {
  signedUp: number | null;
  loginHref: string | null;
  signupHref: string | null;
}) {
  const searchParams = useSearchParams();

  return (
    <LandingPage
      error={searchParams.get("error")}
      message={searchParams.get("message")}
      signedUp={signedUp}
      loginHref={loginHref}
      signupHref={signupHref}
    />
  );
}
