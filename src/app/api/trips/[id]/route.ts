import { NextRequest, NextResponse } from "next/server";
import { prisma } from "@/lib/prisma";
import { AuthService } from "@/lib/auth";
import { ApiResponse, TripResponse } from "@/types/api";
import { withLogging, handleApiError } from "@/lib/middleware";
import { enforcePresetRateLimit } from "@/lib/rateLimit";
import { PerformanceMonitor } from "@/lib/monitoring";
import { omitHiddenTripSpend } from "@/lib/tripSpendVisibility";
import { syncLoadedTrip } from "@/lib/tripSchedule";
import { blockEitherWay } from "@/lib/services/userSafety";

// Get trip by ID
export async function GET(
  request: NextRequest,
  { params }: { params: Promise<{ id: string }> }
) {
  return withLogging(async (req) => {
    const endTimer = PerformanceMonitor.getInstance().startTimer("get_trip_by_id");
    try {
      const limited = await enforcePresetRateLimit(request, "read_hot");
      if (limited) return limited;
      const { id } = await params;
      const tripId = id;

      // Verify authentication
      const authHeader = request.headers.get("authorization");
      if (!authHeader?.startsWith("Bearer ")) {
        return NextResponse.json<ApiResponse>(
          {
            success: false,
            error: "Authorization token required",
          },
          { status: 401 }
        );
      }

      const token = authHeader.substring(7);
      const payload = AuthService.verifyAccessToken(token);

      if (!payload) {
        return NextResponse.json<ApiResponse>(
          {
            success: false,
            error: "Invalid token",
          },
          { status: 401 }
        );
      }

      const currentUserId = payload.userId;

      const tripInclude = {
        coverMedia: true,
        startLocation: true,
        endLocation: true,
        user: {
          select: {
            id: true,
            email: true,
            username: true,
            name: true,
            avatarUrl: true,
            bio: true,
            isPrivate: true,
            createdAt: true,
            updatedAt: true,
          },
        },
        participants: {
          include: {
            user: {
              select: {
                id: true,
                email: true,
                username: true,
                name: true,
                avatarUrl: true,
                bio: true,
                isPrivate: true,
                createdAt: true,
                updatedAt: true,
              },
            },
          },
        },
        finalPosts: {
          where: { userId: currentUserId },
          take: 1,
        },
      } as const;

      let trip = await prisma.trip.findUnique({
        where: { id: tripId },
        include: tripInclude,
      });

      if (!trip) {
        return NextResponse.json<ApiResponse>(
          {
            success: false,
            error: "Trip not found",
          },
          { status: 404 }
        );
      }

      if (await syncLoadedTrip(trip)) {
        trip = await prisma.trip.findUnique({
          where: { id: tripId },
          include: tripInclude,
        });
        if (!trip) {
          return NextResponse.json<ApiResponse>(
            {
              success: false,
              error: "Trip not found",
            },
            { status: 404 }
          );
        }
      }

      // Check if user has access to this trip
      const isOwner = trip.userId === currentUserId;
      const isParticipant = trip.participants.some(
        (p) => p.userId === currentUserId
      );

      if (!isOwner && !isParticipant) {
        if (await blockEitherWay(currentUserId, trip.userId)) {
          return NextResponse.json<ApiResponse>(
            {
              success: false,
              error: "Trip not found",
            },
            { status: 404 }
          );
        }

        // Check if trip owner's profile is public or if current user follows them
        if (trip.user?.isPrivate) {
          const followRelation = await prisma.follow.findUnique({
            where: {
              followerId_followeeId: {
                followerId: currentUserId,
                followeeId: trip.userId,
              },
            },
          });

          if (!followRelation) {
            return NextResponse.json<ApiResponse>(
              {
                success: false,
                error:
                  "Access denied. This trip belongs to a private profile. Follow the user to view their trips.",
              },
              { status: 403 }
            );
          }
        }
      }

      const serializePlace = (place: typeof trip.startLocation) =>
        place
          ? {
              id: place.id,
              name: place.name,
              address: place.address ?? undefined,
              lat: place.lat,
              lng: place.lng,
              placeType: place.placeType,
              source: place.source,
              externalId: place.externalId ?? undefined,
              createdAt: place.createdAt.toISOString(),
              updatedAt: place.updatedAt.toISOString(),
            }
          : undefined;

      const ownFinalPost = trip.finalPosts[0];
      const tripResponse: TripResponse = omitHiddenTripSpend({
        ...trip,
        finalPosts: undefined,
        startDate: trip.startDate?.toISOString() || undefined,
        endDate: trip.endDate?.toISOString() || undefined,
        entryCount: trip.entryCount,
        participantCount: trip.participantCount,
        coverMediaId: trip.coverMediaId ?? undefined,
        startLocationId: trip.startLocationId ?? undefined,
        endLocationId: trip.endLocationId ?? undefined,
        startLocation: serializePlace(trip.startLocation),
        endLocation: serializePlace(trip.endLocation),
        createdAt: trip.createdAt.toISOString(),
        updatedAt: trip.updatedAt.toISOString(),
        user: trip.user
          ? {
            ...trip.user,
            username: trip.user.username ?? undefined,
            name: trip.user.name ?? undefined,
            avatarUrl: trip.user.avatarUrl ?? undefined,
            bio: trip.user.bio ?? undefined,
            createdAt: trip.user.createdAt.toISOString(),
            updatedAt: trip.user.updatedAt.toISOString(),
          }
          : undefined,
        participants: trip.participants.map((p) => ({
          ...p,
          joinedAt: p.joinedAt.toISOString(),
          user: {
            ...p.user,
            username: p.user.username ?? undefined,
            name: p.user.name ?? undefined,
            avatarUrl: p.user.avatarUrl ?? undefined,
            bio: p.user.bio ?? undefined,
            createdAt: p.user.createdAt.toISOString(),
            updatedAt: p.user.updatedAt.toISOString(),
          },
        })),
        coverMedia: trip.coverMedia
          ? {
            ...trip.coverMedia,
            filename: trip.coverMedia.filename ?? undefined,
            size: trip.coverMedia.size ?? undefined,
            tripId: trip.coverMedia.tripId ?? undefined,
            createdAt: trip.coverMedia.createdAt.toISOString(),
          }
          : undefined,
        finalPost: ownFinalPost
          ? {
            ...ownFinalPost,
            createdAt: ownFinalPost.createdAt.toISOString(),
            updatedAt: ownFinalPost.updatedAt.toISOString(),
            publishedAt: ownFinalPost.publishedAt?.toISOString() ?? undefined,
            coverMediaUrl: ownFinalPost.coverMediaUrl ?? undefined,
          }
          : undefined,
      }, isOwner || isParticipant);

      return NextResponse.json<ApiResponse<TripResponse>>({
        success: true,
        data: tripResponse,
      });
    } catch (error: any) {
      return handleApiError(error, {
        endpoint: "GET /trips/[id]",
      });
    } finally {
      endTimer();
    }
  })(request);
}
