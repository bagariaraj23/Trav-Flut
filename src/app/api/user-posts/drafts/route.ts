import { NextRequest, NextResponse } from "next/server";
import {
  withAuth,
  withLogging,
  withRateLimit,
  handleApiError,
  AuthenticatedRequest,
} from "@/lib/middleware";
import { UserPostService } from "@/lib/services/userPost";
import { ApiResponse } from "@/types/api";

async function listDrafts(request: AuthenticatedRequest) {
  try {
    const drafts = await UserPostService.listDrafts(request.user!.userId);
    return NextResponse.json<ApiResponse>({ success: true, data: drafts });
  } catch (error) {
    return handleApiError(error, { endpoint: "GET /user-posts/drafts" });
  }
}

export async function GET(request: NextRequest) {
  return withLogging(async (req) => {
    return withRateLimit(req, "read_hot", async (limited) => {
      return withAuth(limited, listDrafts);
    });
  })(request);
}
