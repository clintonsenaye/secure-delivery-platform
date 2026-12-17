# Decisions

Every design gives something up. This page shows what we chose, what we gave up,
and what went wrong along the way. Unfamiliar word? See [Concepts](concepts.md).

## Choices at a glance

### Delivery and signing

| We chose | Instead of | Because | The cost |
|---|---|---|---|
| Keyless signing | A stored signing key | Nothing to leak | We depend on a public service |
| Cluster pulls changes | Pipeline pushes them | No outside system holds cluster access | Up to about 30 seconds of delay |
| Refuse if Kyverno is down | Allow if it is down | A guard that can be skipped is not a guard | Kyverno problems block new pods |
| Guard checks every image in `demo` | Only images from our registry | Other images would slip past unchecked | Outside images need a written exception |
| A person completes each deploy | A stored key to automate it | Keeps the pipeline free of stored secrets | A few clicks each time |

### Cloud

| We chose | Instead of | Because | The cost |
|---|---|---|---|
| Local cluster for daily work | A cloud cluster | Free | A few AWS features cannot be tested |
| One NAT gateway | One per zone | Saves about $36 a month | One failure stops outgoing traffic |
| Cluster access from named addresses only | Open to the internet | Far fewer people can even try | Update the setting when your address changes |
| Our own small Terraform modules | Large community ones | Easy to read and learn from | We maintain them |
| S3's built-in lock | A separate lock table | One less thing to run | Needs a recent Terraform |

### Prod is planned, never built

A Terraform **plan** previews changes without making them. Planning `prod` finds
mistakes for free, while running it would cost about $185 a month. The Makefile, our
list of shortcut commands, refuses to build it.

### Cost tags

Every AWS resource is labelled with its project, environment, owner and tool. That
shows who to ask about it and what it costs.

### Deleting the root app is safe

```mermaid
flowchart LR
    A["Delete root app"] --> B["Other apps keep running"] --> C["Apply the file again"] --> D["Back to normal"]
    E["Delete one app's<br/>file from Git"] --> F["Only that app is removed"]
```

One wrong command should not take everything down.

### When one deploy a week becomes fifty a day

Completing each deploy by hand would then be too slow. The next steps, in order:

1. Skip the repeat scan on deploy pull requests. The code was already scanned.
2. Use a **GitHub App**, a robot account with its own key, and add that key to the
   [credentials list](security.md#credentials).

## Lessons from three real failures

### 1. The identity that stopped matching

```mermaid
flowchart LR
    A["GitHub added ID numbers<br/>to its tokens"] --> B["Our AWS rule expected<br/>names only"] --> C["Every build refused"] --> D["We matched names<br/>and ID numbers"]
```

The pipeline's log said only "not authorized". **CloudTrail**, the AWS record of every
request, showed the exact text AWS had received. Putting it next to our rule made the
difference obvious.

> **Lesson:** when access is refused, read the log of the system that said no.

### 2. The rule that blocked its own robot

```mermaid
flowchart LR
    A["We protected<br/>the main branch"] --> B["Pipeline could no longer<br/>write to it"] --> C["Pipeline now opens<br/>a pull request"]
```

We could have given the pipeline an exception. But its changes are the ones that
reach the cluster, so it is the last thing that should skip review.

> **Lesson:** if a rule matters, automation follows it too.

### 3. The guard who never turned up

A setting in both policy files was in the wrong place, so Kubernetes rejected them.
The app started anyway, with nobody checking it.

| What you could see | Guard missing | Guard working |
|---|---|---|
| App running | Yes | Yes |
| Website responding | Yes | Yes |
| Error messages in the app | None | None |
| List of policies | **Empty** | Two, both ready |

Now `make argocd-up` fails if the policies are missing, and `make check-policies`
checks at any time.

> **Lesson:** a missing control looks just like a working one. Check that it exists.

Next: [run it yourself](setup.md).
