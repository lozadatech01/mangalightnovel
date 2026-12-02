"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { requireAdmin } from "@/lib/auth/authorization";
import { optionalId, integer } from "@/lib/portal/supply-model";
import { createAdminClient } from "@/lib/supabase/admin";

export async function publishDigitalOffer(form: FormData) {
  const staff = await requireAdmin();
  const item = optionalId(form.get("item"));
  const revision = integer(form.get("revision"), 2147483647);
  const approval = optionalId(form.get("approval"));
  if (!item || !revision) redirect("/admin/supply-work");
  const back = "/admin/supply-work?" + new URLSearchParams({ item, version: String(revision) });
  if (!approval) redirect(back + "&release=failed");

  const db = createAdminClient();
  const options = await db?.rpc("book_release_options", { p_actor: staff.id, p_item: item, p_revision: revision });
  if (options?.error || !Array.isArray(options?.data) ||
    !options.data.some((option: { id: string; state: string }) =>
      option.id === approval && ["ready", "published"].includes(option.state))) redirect(back + "&release=failed");

  const published = await db?.rpc("book_publish_approved_digital", { p_actor: staff.id, p_approval: approval });
  if (published?.error || !published?.data) redirect(back + "&release=failed");
  revalidatePath("/books");
  revalidatePath("/portal");
  redirect(back + "&release=published");
}
