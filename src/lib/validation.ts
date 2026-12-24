import { z } from "zod";

/**
 * Normalize username by replacing Unicode lookalikes with single ASCII letters (a-z, A-Z).
 * Only characters that look like Latin are mapped so input from Cyrillic/Greek keyboards
 * or paste passes validation. We use one-to-one (or to-empty) mappings so length stays
 * within the 3–30 limit. We do NOT map every world script so intentional non-Latin
 * usernames are unchanged; this fixes the "only letters, numbers, underscores" error
 * when users type what they believe is ASCII.
 */
function normalizeUsernameToAscii(s: string): string {
  const map: Record<string, string> = {
    // Cyrillic lowercase → single Latin
    "\u0430": "a", "\u0431": "b", "\u0432": "v", "\u0433": "g", "\u0434": "d",
    "\u0435": "e", "\u0436": "z", "\u0437": "z", "\u0438": "i", "\u0439": "j",
    "\u043a": "k", "\u043b": "l", "\u043c": "m", "\u043d": "n", "\u043e": "o",
    "\u043f": "p", "\u0440": "r", "\u0441": "s", "\u0442": "t", "\u0443": "u",
    "\u0444": "f", "\u0445": "x", "\u0446": "c", "\u0447": "c", "\u0448": "s",
    "\u0449": "s", "\u044a": "", "\u044b": "y", "\u044c": "", "\u044d": "e",
    "\u044e": "u", "\u044f": "a", "\u0456": "i", "\u0457": "i", "\u0458": "j",
    "\u0459": "l", "\u045a": "n", "\u045b": "t", "\u045c": "k", "\u0455": "s",
    "\u0454": "e", "\u045f": "d",
    // Cyrillic uppercase
    "\u0410": "A", "\u0411": "B", "\u0412": "V", "\u0413": "G", "\u0414": "D",
    "\u0415": "E", "\u0416": "Z", "\u0417": "Z", "\u0418": "I", "\u0419": "J",
    "\u041a": "K", "\u041b": "L", "\u041c": "M", "\u041d": "N", "\u041e": "O",
    "\u041f": "P", "\u0420": "R", "\u0421": "S", "\u0422": "T", "\u0423": "U",
    "\u0424": "F", "\u0425": "X", "\u0426": "C", "\u0427": "C", "\u0428": "S",
    "\u0429": "S", "\u042a": "", "\u042b": "Y", "\u042c": "", "\u042d": "E",
    "\u042e": "U", "\u042f": "A", "\u0406": "I", "\u0407": "I", "\u0408": "J",
    "\u0409": "L", "\u040a": "N", "\u040b": "T", "\u040c": "K", "\u0405": "S",
    "\u0404": "E", "\u040f": "D",
    // Greek (lookalikes only) → single Latin
    "\u03b1": "a", "\u03b2": "b", "\u03b5": "e", "\u03b7": "n", "\u03b9": "i",
    "\u03ba": "k", "\u03bc": "m", "\u03bd": "v", "\u03bf": "o", "\u03c0": "p",
    "\u03c1": "p", "\u03c2": "s", "\u03c3": "s", "\u03c4": "t", "\u03c5": "u",
    "\u03c7": "x", "\u03c9": "w", "\u0391": "A", "\u0392": "B", "\u0395": "E",
    "\u0399": "I", "\u039a": "K", "\u039c": "M", "\u039d": "N", "\u039f": "O",
    "\u03a0": "P", "\u03a1": "P", "\u03a3": "S", "\u03a4": "T", "\u03a5": "Y",
    "\u03a7": "X", "\u03a9": "W",
  };
  const re = new RegExp(
    Object.keys(map)
      .map((k) => "\\u" + k.charCodeAt(0).toString(16).padStart(4, "0"))
      .join("|"),
    "gu"
  );
  return s.replace(re, (c) => map[c] ?? c);
}

const usernameSchema = z
  .string()
  .transform((s) => normalizeUsernameToAscii(s.trim()))
  .refine((s) => s.length >= 3, "Username must be at least 3 characters")
  .refine((s) => s.length <= 30, "Username must be less than 30 characters")
  .refine(
    (s) => /^[a-zA-Z0-9_]+$/.test(s),
    "Username can only contain letters, numbers, and underscores"
  )
  .transform((s) => s.toLowerCase());

/** Strip invisible/control chars from email (paste, keyboard suggestions, etc.). */
function normalizeEmailForLookup(email: string): string {
  return email
    .trim()
    .toLowerCase()
    .replace(/[\u200B-\u200D\uFEFF\u00AD]/g, ""); // zero-width, BOM, soft hyphen
}

// Enhanced validation schemas with better error messages and security
export const signupSchema = z.object({
  email: z
    .string()
    .email("Please enter a valid email address")
    .max(255, "Email must be less than 255 characters")
    .transform((email) => normalizeEmailForLookup(email)),
  password: z
    .string()
    .min(8, "Password must be at least 8 characters")
    .max(128, "Password must be less than 128 characters")
    .regex(
      /^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)/,
      "Password must contain at least one lowercase letter, one uppercase letter, and one number"
    ),
  name: z
    .string()
    .min(2, "Name must be at least 2 characters")
    .max(100, "Name must be less than 100 characters")
    .regex(
      /^[a-zA-Z\s'-]+$/,
      "Name can only contain letters, spaces, hyphens, and apostrophes"
    )
    .transform((name) => name.trim()),
  username: usernameSchema,
});

export const loginSchema = z.object({
  email: z
    .string()
    .min(1, "Email or username is required")
    .transform((input) => {
      const trimmed = input.trim();
      // Check if input contains '@' to determine if it's an email
      if (trimmed.includes("@")) {
        // Validate and normalize as email
        const emailSchema = z.string().email("Please enter a valid email address");
        const validatedEmail = emailSchema.parse(trimmed);
        return normalizeEmailForLookup(validatedEmail);
      } else {
        // Validate and normalize as username
        const normalized = normalizeUsernameToAscii(trimmed);
        if (normalized.length < 3) {
          throw new z.ZodError([
            {
              code: "too_small",
              minimum: 3,
              type: "string",
              inclusive: true,
              exact: false,
              message: "Username must be at least 3 characters",
              path: ["email"],
            },
          ]);
        }
        if (normalized.length > 30) {
          throw new z.ZodError([
            {
              code: "too_big",
              maximum: 30,
              type: "string",
              inclusive: true,
              exact: false,
              message: "Username must be less than 30 characters",
              path: ["email"],
            },
          ]);
        }
        if (!/^[a-zA-Z0-9_]+$/.test(normalized)) {
          throw new z.ZodError([
            {
              code: "invalid_string",
              validation: "regex",
              message: "Username can only contain letters, numbers, and underscores",
              path: ["email"],
            },
          ]);
        }
        return normalized.toLowerCase();
      }
    }),
  password: z
    .string()
    .min(1, "Password is required")
    .max(128, "Password is too long"),
});

export const authGoogleSchema = z.object({
  idToken: z.string().min(1, "idToken is required"),
});

const passwordSchema = z
  .string()
  .min(8, "Password must be at least 8 characters")
  .max(128, "Password must be less than 128 characters")
  .regex(
    /^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)/,
    "Password must contain at least one lowercase letter, one uppercase letter, and one number"
  );

export const completeProfileSchema = z.object({
  username: usernameSchema,
  password: passwordSchema,
  name: z
    .string()
    .min(2, "Name must be at least 2 characters")
    .max(100, "Name must be less than 100 characters")
    .regex(
      /^[a-zA-Z\s'-]+$/,
      "Name can only contain letters, spaces, hyphens, and apostrophes"
    )
    .transform((name) => name.trim())
    .optional(),
});

export const updateProfileSchema = z.object({
  name: z
    .string()
    .min(2, "Name must be at least 2 characters")
    .max(100, "Name must be less than 100 characters")
    .regex(
      /^[a-zA-Z\s'-]+$/,
      "Name can only contain letters, spaces, hyphens, and apostrophes"
    )
    .transform((name) => name.trim())
    .optional(),
  username: usernameSchema.optional(),
  bio: z
    .union([
      z.string().max(200, "Bio must be 200 characters or less").transform((bio) => {
        const trimmed = bio.trim();
        return trimmed.length > 0 ? trimmed : null;
      }),
      z.null(),
    ])
    .optional(),
  avatarUrl: z
    .string()
    .url("Please enter a valid URL")
    .max(2048, "URL is too long")
    .optional(),
  isPrivate: z
    .union([
      z.boolean(),
      z.string().transform((val) => {
        // Handle string "true"/"false" from form data or query params
        if (val === "true" || val === "1") return true;
        if (val === "false" || val === "0") return false;
        throw new Error("isPrivate must be a boolean or 'true'/'false' string");
      }),
    ])
    .optional(),
});

// Trip validation schemas with enhanced security
export const createTripSchema = z
  .object({
    title: z
      .string()
      .min(1, "Title is required")
      .max(100, "Title must be less than 100 characters")
      .transform((title) => title.trim()),
    // destinationPlaceIds: z.array(z.string().uuid("Invalid place ID")).optional(),
    description: z
      .union([
        z
          .string()
          .max(500, "Description must be less than 500 characters")
          .transform((desc) => desc.trim()),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] description validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    startDate: z
      .string()
      .optional()
      .refine((date) => {
        if (date == null) return true;
        const parsedDate = new Date(date);
        if (isNaN(parsedDate.getTime())) return false;
        // Two minutes of clock skew so "start now" from the device is not rejected.
        return parsedDate.getTime() >= Date.now() - 2 * 60 * 1000;
      }, "Start time cannot be in the past"),
    endDate: z
      .string()
      .optional()
      .refine((date) => {
        if (date == null) return true;
        return !isNaN(new Date(date).getTime());
      }, "End time must be a valid date"),
    scheduleTimezone: z
      .string()
      .optional()
      .refine((zone) => {
        if (zone == null || zone === "") return true;
        try {
          Intl.DateTimeFormat("en-US", { timeZone: zone });
          return true;
        } catch {
          return false;
        }
      }, "Timezone must be an IANA name"),
    destinationPlaceIds: z
      .array(z.string().uuid("Invalid place id"))
      .min(1, "At least one destination is required")
      .max(10, "Maximum 10 destinations allowed"),
    mood: z
      .union([
        z.enum([
          "RELAXED",
          "ADVENTURE",
          "SPIRITUAL",
          "CULTURAL",
          "PARTY",
          "MIXED",
        ]),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] mood validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    type: z
      .union([
        z.enum(["SOLO", "GROUP", "COUPLE", "FAMILY"]),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] type validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    coverMediaId: z
      .union([
        z.string().uuid("Invalid media ID format"),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] coverMediaId validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
  })
  .refine(
    (data) => {
      if (data.startDate && data.endDate) {
        const startDate = new Date(data.startDate);
        const endDate = new Date(data.endDate);

        console.log(
          `[DEBUG] Date range validation - Start: ${startDate.toISOString()}, End: ${endDate.toISOString()}`
        );
        console.log(`[DEBUG] Is end after start: ${startDate < endDate}`);

        return startDate < endDate;
      }
      return true;
    },
    {
      message: "End date must be after start date",
      path: ["endDate"],
    }
  );

const ianaTimezoneSchema = z.string().refine((zone) => {
  try {
    Intl.DateTimeFormat("en-US", { timeZone: zone });
    return true;
  } catch {
    return false;
  }
}, "Timezone must be an IANA name");

export const updateTripDatesSchema = z
  .object({
    startDate: z.string().optional(),
    endDate: z.union([z.string(), z.null()]).optional(),
    scheduleTimezone: ianaTimezoneSchema.optional(),
    extend: z.boolean().optional(),
  })
  .refine(
    (data) =>
      data.startDate !== undefined ||
      data.endDate !== undefined ||
      data.scheduleTimezone !== undefined,
    { message: "Provide a start time, an end time, or a timezone" }
  );

export const createThreadEntrySchema = z
  .object({
    type: z.enum(["TEXT", "MEDIA", "LOCATION"]),
    contentText: z
      .union([
        z
          .string()
          .max(1000, "Content must be less than 1000 characters")
          .transform((text) => {
            const trimmed = text.trim();
            return trimmed.charAt(0).toUpperCase() + trimmed.slice(1);
          }),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] contentText validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    mediaId: z
      .union([
        z.string().uuid("Invalid media ID format"),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] mediaId validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    locationName: z
      .union([
        z
          .string()
          .max(200, "Location name must be less than 200 characters")
          .transform((name) => name.trim()),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] locationName validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    gpsCoordinates: z
      .union([
        z.object({
          lat: z
            .number()
            .min(-90, "Latitude must be between -90 and 90")
            .max(90, "Latitude must be between -90 and 90"),
          lng: z
            .number()
            .min(-180, "Longitude must be between -180 and 180")
            .max(180, "Longitude must be between -180 and 180"),
        }),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] gpsCoordinates validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
    placeId: z
      .union([z.string().uuid("Invalid place id"), z.null(), z.undefined()])
      .optional(),
    taggedUsernames: z
      .union([
        z
          .array(
            z
              .string()
              .min(3, "Username must be at least 3 characters")
              .max(30, "Username too long")
              .regex(/^[a-zA-Z0-9_]+$/, "Invalid username format")
          )
          .max(10, "Maximum 10 users can be tagged"),
        z.null(),
        z.undefined(),
      ])
      .optional()
      .transform((val) => {
        console.log(
          `[DEBUG] taggedUsernames validation - received: ${val}, type: ${typeof val}`
        );
        return val;
      }),
  })
  .refine(
    (data) => {
      // Type-specific validation
      switch (data.type) {
        case "TEXT":
          return data.contentText && data.contentText.length > 0;
        case "MEDIA":
          return !!data.mediaId;
        case "LOCATION":
          return (
            !!data.placeId ||
            (!!data.locationName && data.locationName.length > 0)
          );
        default:
          return false;
      }
    },
    {
      message: "Required fields missing for entry type",
    }
  );

export const patchThreadEntryTextSchema = z.object({
  contentText: z
    .string()
    .min(1, "Content is required")
    .max(1000, "Content must be less than 1000 characters")
    .transform((text) => {
      const trimmed = text.trim();
      if (trimmed.length === 0) return trimmed;
      return trimmed.charAt(0).toUpperCase() + trimmed.slice(1);
    }),
});

/** Participant self-leave: if true, purge author's thread entries (ongoing trips only). */
export const leaveTripSchema = z.object({
  removeMyData: z.boolean(),
});

export const addParticipantSchema = z.object({
  userId: z.string().uuid("Invalid user ID format"),
  role: z
    .string()
    .max(50, "Role name is too long")
    .regex(/^[a-zA-Z_]+$/, "Role can only contain letters and underscores")
    .optional(),
});

export const finalPostTemplateChoiceSchema = z.enum([
  "postcard",
  "map_first",
  "thread_reel",
]);

export const updateFinalPostSchema = z.object({
  summaryText: z
    .string()
    .min(1, "Summary text is required")
    .max(2000, "Summary must be less than 2000 characters")
    .transform((text) => text.trim())
    .optional(),
  curatedMedia: z
    .array(z.string().url("Invalid media URL"))
    .max(20, "Maximum 20 media items allowed")
    .optional(),
  caption: z
    .string()
    .max(500, "Caption must be less than 500 characters")
    .transform((caption) => caption.trim())
    .optional()
    .nullable(),
  coverMediaUrl: z.string().url("Invalid media URL").optional().nullable(),
  templateChoice: finalPostTemplateChoiceSchema.optional(),
});

// Pagination schema
export const paginationSchema = z.object({
  page: z
    .string()
    .regex(/^\d+$/, "Page must be a number")
    .transform(Number)
    .refine((n) => n >= 1, "Page must be at least 1")
    .default("1"),
  limit: z
    .string()
    .regex(/^\d+$/, "Limit must be a number")
    .transform(Number)
    .refine((n) => n >= 1 && n <= 100, "Limit must be between 1 and 100")
    .default("20"),
});

// File upload validation
export const fileUploadSchema = z.object({
  filename: z
    .string()
    .min(1, "Filename is required")
    .max(255, "Filename is too long")
    .regex(/^[a-zA-Z0-9._-]+$/, "Invalid filename format"),
  contentType: z
    .string()
    .regex(
      /^(image\/(jpeg|jpg|png|gif|webp|heic|heif)|video\/(mp4|mov|quicktime|m4v|x-m4v|avi|x-msvideo))$/,
      "Unsupported file type"
    ),
  size: z
    .number()
    .min(1, "File cannot be empty")
    .max(50 * 1024 * 1024, "File size cannot exceed 50MB"), // 50MB limit
});

// Search and filter schemas
export const tripFilterSchema = z.object({
  status: z.enum(["UPCOMING", "ONGOING", "ENDED"]).optional(),
  mood: z
    .enum(["RELAXED", "ADVENTURE", "SPIRITUAL", "CULTURAL", "PARTY", "MIXED"])
    .optional(),
  type: z.enum(["SOLO", "GROUP", "COUPLE", "FAMILY"]).optional(),
  startDate: z.string().datetime().optional(),
  endDate: z.string().datetime().optional(),
});

// Rate limiting validation
export const rateLimitSchema = z.object({
  maxRequests: z.number().min(1).max(1000).default(100),
  windowMs: z.number().min(1000).max(3600000).default(60000), // 1 second to 1 hour
});

// Engagement validation schemas
export const createLikeSchema = z.object({
  entityType: z.enum(["TRIP_FINAL_POST", "TRIP_THREAD_ENTRY", "COMMENT", "USER_POST"]),
  entityId: z.string().uuid("Invalid entity ID format"),
});

export const deleteLikeSchema = z.object({
  entityType: z.enum(["TRIP_FINAL_POST", "TRIP_THREAD_ENTRY", "COMMENT", "USER_POST"]),
  entityId: z.string().uuid("Invalid entity ID format"),
});

export const createCommentSchema = z.object({
  entityType: z.enum(["TRIP_FINAL_POST", "TRIP_THREAD_ENTRY", "USER_POST"]),
  entityId: z.string().uuid("Invalid entity ID format"),
  contentText: z
    .string()
    .min(1, "Comment cannot be empty")
    .max(250, "Comment must be less than 250 characters")
    .transform((text) => text.trim())
    .refine((text) => text.length > 0, {
      message: "Comment cannot be empty or only whitespace",
    }),
  parentCommentId: z
    .string()
    .uuid("Invalid parent comment ID format")
    .optional(),
});

export const createShareSchema = z.object({
  entityType: z.enum(["TRIP_FINAL_POST", "USER_POST"]),
  entityId: z.string().uuid("Invalid entity ID format"),
  shareType: z.enum(["DEEP_LINK", "WEB_LINK", "EXTERNAL"]),
  shareSource: z.enum(["SYSTEM_SHEET", "IN_APP_DM"]).optional().default("SYSTEM_SHEET"),
  expiresAt: z
    .string()
    .datetime()
    .optional()
    .transform((val) => (val ? new Date(val) : undefined))
    .refine((date) => !date || date > new Date(), {
      message: "Expiration date must be in the future",
    }),
});

export const EXPENSE_CURRENCY_VALUES = [
  "INR",
  "USD",
  "EUR",
  "AED",
  "GBP",
  "SGD",
  "AUD",
  "CAD",
] as const;

const expenseShareInput = z.object({
  userId: z.string().uuid("Invalid user ID"),
  shareMinor: z.number().int().min(0),
});

const expensePercentInput = z.object({
  userId: z.string().uuid("Invalid user ID"),
  bps: z.number().int().min(0).max(10000),
});

const expenseWeightInput = z.object({
  userId: z.string().uuid("Invalid user ID"),
  weight: z.number().int().min(0),
});

export const createExpenseSchema = z
  .object({
    title: z
      .string()
      .min(1, "Title is required")
      .max(80, "Title must be less than 80 characters")
      .transform((t) => t.trim()),
    category: z.enum([
      "FOOD",
      "STAY",
      "TRANSPORT",
      "ACTIVITIES",
      "SHOPPING",
      "OTHER",
    ]),
    amountMinor: z
      .number()
      .int()
      .min(1, "Amount must be at least 1")
      .max(1_000_000_000, "Amount exceeds the maximum"),
    payerId: z.string().uuid("Invalid payer ID"),
    splitMethod: z.enum(["EQUAL", "EXACT", "PERCENT", "SHARES"]),
    memberIds: z
      .array(z.string().uuid("Invalid user ID"))
      .min(1, "Select at least one person to split with"),
    shares: z.array(expenseShareInput).optional(),
    percentBps: z.array(expensePercentInput).optional(),
    weights: z.array(expenseWeightInput).optional(),
    note: z
      .string()
      .max(500, "Note must be less than 500 characters")
      .transform((t) => t.trim())
      .optional()
      .nullable(),
  })
  .superRefine((data, ctx) => {
    if (data.splitMethod === "EXACT" && (!data.shares || data.shares.length === 0)) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Exact split requires share amounts",
        path: ["shares"],
      });
    }
    if (data.splitMethod === "PERCENT" && (!data.percentBps || data.percentBps.length === 0)) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Percent split requires percentages",
        path: ["percentBps"],
      });
    }
    if (data.splitMethod === "SHARES" && (!data.weights || data.weights.length === 0)) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        message: "Shares split requires weights",
        path: ["weights"],
      });
    }
  });

export const createSettlementSchema = z.object({
  fromUserId: z.string().uuid("Invalid payer ID"),
  toUserId: z.string().uuid("Invalid payee ID"),
  amountMinor: z
    .number()
    .int()
    .min(1, "Amount must be at least 1")
    .max(1_000_000_000, "Amount exceeds the maximum"),
});

export const updateExpenseSettingsSchema = z.object({
  expenseCurrency: z.enum(EXPENSE_CURRENCY_VALUES).optional(),
  spendVisibleOnDiscover: z.boolean().optional(),
});
