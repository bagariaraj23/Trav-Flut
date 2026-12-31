-- AlterTable
ALTER TABLE "trip_thread_entries" ADD COLUMN "parentEntryId" TEXT;

-- CreateIndex
CREATE INDEX "trip_thread_entries_parentEntryId_idx" ON "trip_thread_entries"("parentEntryId");

-- AddForeignKey
ALTER TABLE "trip_thread_entries" ADD CONSTRAINT "trip_thread_entries_parentEntryId_fkey" FOREIGN KEY ("parentEntryId") REFERENCES "trip_thread_entries"("id") ON DELETE CASCADE ON UPDATE CASCADE;
