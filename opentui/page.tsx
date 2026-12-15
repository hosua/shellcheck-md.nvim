// A ShellCheck wiki page as an OpenTUI app (`ui.app`): the core's MdView inside the float, drawn
// with the editor's theme tokens. Lua keeps the cache and the browser; the app asks for them
// through the two handlers below, and the float's border carries the legend MdView publishes.
//
//   browser {}            open the page in the browser (`o`)
//   link { href }         open a web link of the page in the browser (`⏎` after Tab)
//
// Standalone (`opentui-nvim app opentui/page.tsx --args-file=…`) every call rejects, which the
// frame tests use: the page is the `md` arg.
import { AppWindow, useApp } from "opentui-nvim/app";
import type { PriorityItem } from "opentui-nvim/legend";
import { type MdKey, MdView } from "opentui-nvim/mdview";
import { useState } from "react";

export interface PageArgs {
  md: string;
  title: string;
  url?: string;
}

function Page({ args }: { args: PageArgs }) {
  const app = useApp();
  const [legend, setLegend] = useState<PriorityItem[]>([]);
  const problem = (e: Error) => app.setTitle(e.message, { danger: true });
  const keys: MdKey[] = [
    { key: "o", desc: "browser", run: () => void app.call("browser", {}).catch(problem), priority: 3 },
  ];
  return (
    <AppWindow legend={legend}>
      {(inner) => (
        <MdView
          content={args.md}
          title={args.title}
          legend={false}
          truecolor={app.theme.truecolor}
          header={false}
          size={inner}
          keys={keys}
          onQuit={() => app.close("quit")}
          onLink={(link) => void app.call("link", { href: link.href }).catch(problem)}
          onLegend={setLegend}
        />
      )}
    </AppWindow>
  );
}

export default function main(args: PageArgs) {
  return <Page args={args} />;
}
