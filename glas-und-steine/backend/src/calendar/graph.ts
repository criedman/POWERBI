import type { Config } from "../config.js";

/** Anbindung an Outlook über Microsoft Graph. Als Interface, damit Tests einen Fake verwenden können. */

export interface TokenSet {
  access_token: string;
  refresh_token: string;
  expires_in: number; // Sekunden
}

export interface EventInput {
  subject: string;
  body: string;
  start: Date;
  end: Date;
  attendees: { email: string; name?: string }[];
}

export interface CalendarEvent {
  id: string;
  subject: string;
  start: string; // ISO, UTC
  end: string;
  is_all_day: boolean;
  web_link: string | null;
}

export interface CalendarProvider {
  authorizeUrl(state: string): string;
  exchangeCode(code: string): Promise<TokenSet>;
  refresh(refreshToken: string): Promise<TokenSet>;
  createEvent(accessToken: string, ev: EventInput): Promise<{ id: string; web_link: string | null }>;
  updateEvent(accessToken: string, eventId: string, ev: EventInput): Promise<void>;
  listEvents(accessToken: string, from: Date, to: Date): Promise<CalendarEvent[]>;
}

const GRAPH = "https://graph.microsoft.com/v1.0";
const SCOPES = "offline_access User.Read Calendars.ReadWrite";

export class GraphError extends Error {
  constructor(
    public readonly status: number,
    body: string,
  ) {
    super(`Microsoft Graph ${status}: ${body.slice(0, 500)}`);
  }
}

function toGraphEvent(ev: EventInput) {
  return {
    subject: ev.subject,
    body: { contentType: "text", content: ev.body },
    start: { dateTime: ev.start.toISOString().replace("Z", ""), timeZone: "UTC" },
    end: { dateTime: ev.end.toISOString().replace("Z", ""), timeZone: "UTC" },
    attendees: ev.attendees.map((a) => ({
      emailAddress: { address: a.email, name: a.name ?? a.email },
      type: "required",
    })),
  };
}

export function createGraphProvider(config: Config): CalendarProvider {
  const tokenUrl = `https://login.microsoftonline.com/${config.MS_TENANT}/oauth2/v2.0/token`;

  async function tokenRequest(params: Record<string, string>): Promise<TokenSet> {
    const res = await fetch(tokenUrl, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        client_id: config.MS_CLIENT_ID,
        client_secret: config.MS_CLIENT_SECRET,
        scope: SCOPES,
        ...params,
      }),
    });
    if (!res.ok) throw new GraphError(res.status, await res.text());
    return (await res.json()) as TokenSet;
  }

  async function graph(accessToken: string, path: string, init: RequestInit = {}) {
    const res = await fetch(`${GRAPH}${path}`, {
      ...init,
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
        Prefer: 'outlook.timezone="UTC"',
        ...init.headers,
      },
    });
    if (!res.ok) throw new GraphError(res.status, await res.text());
    return res.status === 204 ? null : res.json();
  }

  return {
    authorizeUrl(state) {
      const params = new URLSearchParams({
        client_id: config.MS_CLIENT_ID,
        response_type: "code",
        redirect_uri: config.MS_REDIRECT_URI,
        response_mode: "query",
        scope: SCOPES,
        state,
      });
      return `https://login.microsoftonline.com/${config.MS_TENANT}/oauth2/v2.0/authorize?${params}`;
    },
    exchangeCode: (code) =>
      tokenRequest({ grant_type: "authorization_code", code, redirect_uri: config.MS_REDIRECT_URI }),
    refresh: (refreshToken) => tokenRequest({ grant_type: "refresh_token", refresh_token: refreshToken }),

    async createEvent(accessToken, ev) {
      const data = (await graph(accessToken, "/me/events", {
        method: "POST",
        body: JSON.stringify(toGraphEvent(ev)),
      })) as { id: string; webLink?: string };
      return { id: data.id, web_link: data.webLink ?? null };
    },

    async updateEvent(accessToken, eventId, ev) {
      await graph(accessToken, `/me/events/${encodeURIComponent(eventId)}`, {
        method: "PATCH",
        body: JSON.stringify(toGraphEvent(ev)),
      });
    },

    async listEvents(accessToken, from, to) {
      const events: CalendarEvent[] = [];
      let path: string | null =
        `/me/calendarView?${new URLSearchParams({
          startDateTime: from.toISOString(),
          endDateTime: to.toISOString(),
          $select: "id,subject,start,end,isAllDay,webLink",
          $orderby: "start/dateTime",
          $top: "100",
        })}`;
      while (path) {
        const data = (await graph(accessToken, path)) as {
          value: { id: string; subject: string; start: { dateTime: string }; end: { dateTime: string }; isAllDay: boolean; webLink?: string }[];
          "@odata.nextLink"?: string;
        };
        for (const e of data.value) {
          events.push({
            id: e.id,
            subject: e.subject,
            start: new Date(e.start.dateTime + "Z").toISOString(),
            end: new Date(e.end.dateTime + "Z").toISOString(),
            is_all_day: e.isAllDay,
            web_link: e.webLink ?? null,
          });
        }
        const next: string | undefined = data["@odata.nextLink"];
        path = next ? next.replace(GRAPH, "") : null;
      }
      return events;
    },
  };
}
