import pf.Sleep
import pf.Stderr
import pf.Stdout
import BouncerSession
import BouncerProfiles
import Endpoint

BouncerApp :: [].{
	run! : U16, U16, Str, Str => Try({}, _)
	run! = |listen_port, upstream_port, nick, password| {
		profile = BouncerProfiles.single!(listen_port, upstream_port, nick, password)?
		loop!([profile])
	}

	networks! : {} => Try({}, _)
	networks! = |_| loop!(BouncerProfiles.read!({})?)
}

loop! : List(BouncerProfiles.Profile) => Try({}, _)
loop! = |profiles| {
	limit = Endpoint.client_limit!({})?
	slots = List.repeat(0, limit).map_with_index(|_, index| index)
	var $networks = []
	for profile in profiles {
		$networks = $networks.append(BouncerSession.start!(profile)?)
	}
	while !$networks.is_empty() {
		var $next = []
		var $waiting = True
		for net in $networks {
			match cycle!(net, slots) {
				Ok(updated) => {
					match updated.status {
						Waiting(_, _) => {}
						_ => {
							$waiting = False
						}
					}
					$next = $next.append(updated)
				}
				Err(err) => {
					if net.profile.name == "" {
						return Err(err)
					}
					_ = Stderr.line!("Stopped profile ${net.profile.name}: ${Str.inspect(err)}")?
				}
			}
		}
		if $waiting {
			_ = Sleep.millis!(5)?
		}
		$networks = $next
	}
	Err(NoActiveProfiles)
}

cycle! : BouncerSession.Network, List(U64) => Try(BouncerSession.Network, _)
cycle! = |net, slots| bind!(BouncerSession.step!(net, slots)?)

bind! : BouncerSession.Network => Try(BouncerSession.Network, _)
bind! = |net| match (net.status, net.listener) {
	(Online(_), Unbound) => {
		listener = Endpoint.listen!(net.profile.listen)?
		suffix = if (net.profile.name == "") "" else " ${net.profile.name}"
		_ = Stdout.line!("LISTEN ${listener.local_port!()?.to_str()}${suffix}")?
		Ok({ ..net, listener: Bound(listener) })
	}
	_ => Ok(net)
}
