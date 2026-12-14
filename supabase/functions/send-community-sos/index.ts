import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.119.0";
import { notificationHandler } from "../_shared/notifications.ts";
serve(notificationHandler("community", { createClient }));
