import { createClient } from '@supabase/supabase-js'

const supabaseUrl = import.meta.env.VITE_SUPABASE_URL
const supabaseAnonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

export const supabase =
  supabaseUrl && supabaseAnonKey
    ? createClient(supabaseUrl, supabaseAnonKey)
    : null

function isNetworkFailure(error) {
  const message = error instanceof Error ? error.message : ''
  return /fetch failed|network error|failed to fetch|load failed|econn|enotfound|timed out/i.test(message)
}

export async function checkSupabaseConnection() {
  if (!supabase) {
    return { connectivity: 'not-configured', database: 'not-tested' }
  }

  try {
    const { error } = await supabase
      .from('_campusvese_connectivity_probe')
      .select('id')
      .limit(0)

    if (!error) {
      return { connectivity: 'reachable', database: 'query-succeeded' }
    }

    if (error.code === 'PGRST205' || error.code === '42P01') {
      return { connectivity: 'reachable', database: 'probe-table-not-found' }
    }

    if (error.code === '42501' || error.code === 'PGRST301' || error.code === 'PGRST302') {
      return { connectivity: 'reachable', database: 'authorization-rejected' }
    }

    if (error.code) {
      return { connectivity: 'reachable', database: 'server-error', errorCode: error.code }
    }

    return isNetworkFailure(error)
      ? { connectivity: 'unreachable', database: 'not-tested' }
      : { connectivity: 'reachable', database: 'server-response' }
  } catch (error) {
    if (isNetworkFailure(error)) {
      return { connectivity: 'unreachable', database: 'not-tested' }
    }

    throw error
  }
}
