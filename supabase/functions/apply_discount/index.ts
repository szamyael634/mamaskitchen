// Example Supabase Edge Function (TypeScript) to apply a discount securely.
// This function validates the incoming JWT, checks ownership, and then uses
// the Supabase service role key to call the RPC `apply_discount_rpc`.

import { serve } from 'std/server';
import { createClient } from '@supabase/supabase-js';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

const supa = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

serve(async (req) => {
  try {
    const auth = req.headers.get('authorization') || '';
    const body = await req.json();
    const { product_id, discount_pct, discount_price } = body;

    if (!auth.startsWith('Bearer ') || !product_id || !discount_pct) {
      return new Response('Bad request', { status: 400 });
    }

    // Verify the JWT and get user info
    const userRes = await fetch(`${SUPABASE_URL}/auth/v1/user`, { headers: { Authorization: auth } });
    if (!userRes.ok) return new Response('Unauthorized', { status: 401 });
    const user = await userRes.json();
    const userId = user?.id;

    // Verify ownership: ensure product.owner_id == userId
    const { data: prod } = await supa.from('products').select('owner_id').eq('id', product_id).maybeSingle();
    if (!prod || prod.owner_id !== userId) {
      return new Response('Forbidden', { status: 403 });
    }

    // Call RPC using service role key
    const rpc = await supa.rpc('apply_discount_rpc', {
      in_product_id: product_id,
      in_discount_pct: discount_pct,
      in_discount_price: discount_price ?? null,
      in_actor_id: userId,
    });

    if (rpc.error) {
      return new Response(JSON.stringify(rpc.error), { status: 500 });
    }

    return new Response(JSON.stringify({ success: true }), { status: 200 });
  } catch (err) {
    return new Response(String(err), { status: 500 });
  }
});
