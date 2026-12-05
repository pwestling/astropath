# NixOS module for Astropath database backups. This file is the source of truth; the vps infra flake
# imports this repo as an input via nixosModules.default.
{ config, pkgs, ... }:

let
  backupCommand = pkgs.writeShellApplication {
    name = "astropath-db-backup";
    runtimeInputs = [ config.services.postgresql.finalPackage pkgs.age pkgs.awscli2 pkgs.coreutils ];
    text = ''
      set -euo pipefail
      umask 077
      export AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID"
      export AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
      export AWS_DEFAULT_REGION=auto
      export AWS_EC2_METADATA_DISABLED=true
      export AWS_CONFIG_FILE=/dev/null
      export AWS_SHARED_CREDENTIALS_FILE=/dev/null

      endpoint="https://$R2_ACCOUNT_ID.r2.cloudflarestorage.com"
      stamp="$(date -u +%Y%m%dT%H%M%SZ)"
      temporary="$(mktemp -d "$STATE_DIRECTORY/tmp.XXXXXXXX")"
      trap 'rm -rf -- "$temporary"' EXIT

      # FORCE RLS applies even to the table owner. Refuse a partial backup unless
      # every protected table explicitly grants this login an unrestricted SELECT.
      missing_policy="$(psql --no-psqlrc --host=/run/postgresql --username=astropath \
        --dbname=astropath --tuples-only --no-align --set=ON_ERROR_STOP=1 --command="
          SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname='public' AND c.relrowsecurity AND (
            EXISTS (SELECT 1 FROM pg_policy p WHERE p.polrelid=c.oid
              AND NOT p.polpermissive AND p.polcmd IN ('*','r')) OR NOT EXISTS (
            SELECT 1 FROM pg_policy p WHERE p.polrelid=c.oid AND p.polpermissive
            AND p.polcmd IN ('*','r') AND pg_get_expr(p.polqual,p.polrelid)='true'
            AND (0=ANY(p.polroles) OR (SELECT oid FROM pg_roles WHERE rolname=current_user)=ANY(p.polroles))))")"
      test "$missing_policy" = 0
      pg_dump --enable-row-security --host=/run/postgresql --username=astropath --dbname=astropath \
        --format=custom --file="$temporary/astropath.dump"
      age \
        -r age1pq1mhvhqfchhjr4kj3fz22rggqmjqurzdrjgmzdp3dzgpfrze7d4jc84nsxf3alkm7vrsghu53x87u5f5vj0vjze0xnpx7khvx27e7zms6v89l3p3njgdwz8gc85n54rlcsh4kwww858wujn6ff8czyrkxtvhx4tjt4nq5dvy2ckla8pwekek02wwdvnp05aet3mg62e6wu2j7jng2yy9ce54sjhlz5tjqmq28cchnhnfq5wag9glcjp7dh9yyjprl4pqmemaq4g7v8hfpef7t9q3jwlyqrmu537z54td5vzmjvg9t7mfjn934jzngm7uqj46c39yrz5fpy4dkwp4urczr58tz7se7rg0yyksamlmxgu0dscqjukzgxp8zqnasfqqekpuwrjll4vnsvg6hj9vy94zf5rea8fenggrt74w2y3tztypkgcjkc4mxx2rm49yxd59kqhzvch6lgp43sc70yyfcndj9z6wxv6kvvvl9kcw8x25nweut97jm58xquxx539rjvj6nlep2j5gwzt68keef7nxxs5jlarvp6wu2hfuph3h8egfmxhyradjgjeqzk95t8cgdxw0dgpdhd7ev3mm3pvp0u0795pd9kv3tgsat6y5dsxn68tlqjsp6mks3h2mz3pkn42y3xeecdfrx08rz0qv502zuem33q9smzy8dxhd04ec3v5nsxafchnwyhj8v6dv5alu60ulgqesn53fkvtznk6fyy7lzkh4wzmay2ewueguhxesug432h80gnt0yup7rnqcq7kad0scx0rsavgyv50hzk25q63d9wlnyrpudxjfz8qpwzfngau2yy0dpedrahgxp3fqk5klkn2ksxavehzn4y0aqr06xxwws2lgfw6pkdf94mlrkr3s0lcgly2uh8veg3xdexwaszktejwq95mdr5gc9jmvzcx8cmyhwdjcdn93xmqxjxx2p99rdp9n3jw06mc4aqffs2a0vp0rxkgrl3ttxpk68rjfqd0vqhl6sf5tf3zxhv5ju7rqzlk7qhnjr8r97pq46kygukpxyj8x6yv9kzwl3lwgn75pyx7feyrgpxacyeqgwa32tlj3rwc6vuvawtfzw9k7rqk5j3cnrm6ey45h5em74sjkhxzepvzxakfyrdlqs69xv2pgh2pqy5c7z63gtwmhqyz0j3xz5zstxjjzk3m5d8wrtkj6s4kt46vjjq6yc808zwaya4kascd3qg839aqc4wfas3lsuq96shycjtnggu43ulrk99epuk8adzw2hkqfxnul8hzf38qgy9yjjqq7rlc8cxc35z75ujjrmfvrwzdzysqe0l2j92mf9sufnjjd5zy42pg55475jxw5m2yuyuezymxsz9e0gzk96tdxnzhfvmqa36h6yyz3aykj4n7w5e8vxzf3lnjqp92xyukm99w9uct255u8m9q05nchz5xd6ljf6xhkrcun8rpxsnhda0af8jfj3uu4zf9equpmhkty00qu96u6y23em33dvm0ewuk5uxfx2s5ju076xqrkfe5y4phreg3gnx7vqvp9dres0pwtkvveyzxkmq2pywlrvyypxerh5ke2gcxuzcwuzv20s80ym4fzulyg52rv4yajj50qmgnlk4g5hly5rdcpdltg9nzec64mlnn3cnr873f25htgzg04e4ud2qzqktrp3m59wydan9rxsr3zgeggmvszx69qg69enttf5e92u9t8g3twft5gqsu9725n2n03d9v0lss3wjc092m9yr95q3ldds8rvqvgr66s748y47rkfpddle9c4n3326ad89ws9zf82h6qt4ru9dhj7szs7vjt4laejn38yz005jyxfxgv56etsnfk4exnsnywufaldjk3jrytaa4s35j46qp9wfgma97jvcecjzxpp5jfvkghejlc8zdnqxheamrgwlwnmc \
        -r age1pq1yfv8khe4vy3myyq0227l7m95jlw2lapyfh5n8x4x2jngg5dt60gv4x4uy4vdvet39gfdw7u4wf7fhq5fd80vf2pzk32tudgd8mkflz7rjsgk3zsm6vpg379rxnrnzctxsdksz7vklzxlj73f7tuv4t8q8xev8rp4w4cl64ndpvscqjlujn04dfeeyc4h76qsq2vx7sq524xx39pw5c6t555w303nhjmrp85r2f3vu98uh4rlpdf9cnzyx94dw4vvn094z26f5jfzfugfzg9j3xcpgu4dfsf3ed2yz6vs956ejt57v97mdnyywzn49503rr7f2rr692vm9duxw4dz9hcppcuyp99r5pjnehrmndyfrdx8f05hdrrrndhyy42xc3sq9dmpgtpqyh5aja2lfa6tta5rg5akrug22qjmcjkp72nnxay964dt547asu5m40q6arrrk3vp7a7fqldxnzl6j2v5z4sju6wffzvk0rfevw0njf34qargdsjqxdyytm8ajm7atwl9xevqey9slag6hqpu0zrn8zqdn09hg0eu7lxxkvx5xhah9qv8f4z3uljfl9094fpts0gcwfert4w9ucjhthr44yk0jtlzkw0f6jvtz3vn0rw5qzcffdj62se73pjureshatx2p8nwznvh0dhmwzdkwwphch89n57vx3hxerqrcs5c5ae897hc3gz6xcw0673gqwytavjp0rejtdpk33ql2qv0s5p2apkz2z4ghwjap9acqu9r53gt3ct499wc8vkzp04q6d6hdfy7yrrkeu2s45empd4k9v4sxzfj6e2s0yjn3v32rpxa24v3a3k8gvqjne4zdgcch9kaxu4m57a3gxcmh7f904ytsr0wssx8qjnq0da544gew488928k308r5qqq05ug9keff448y0r6lxrpdeqedx3vvdf9zryv029umfmywvjuzdyjg6utdjttefdt3sqgxdr5hptvdpw5vjrfsnphe3r68jt4l9s9w7wnhsuqw0hchfv4dcmalqnng0tssma9svpyc223g32667qjhk3ytgst89fpvx698axvt34xgcxx90t3ftdt2pjy3qahyu9v5vh89et45kum5wgkzk507djrx44g5cp2xywqjy9kgqz8sad3us9pe8gujpzwy4r3y5jdhmk8r2dqxuyejxcces6y55sxhzpm9fzykuzy5xthj0x6wprfkazxdathqtnaezzzkgfaas4q6s6hc2ng2mq893tsnvt895nyn6qrkwl3ke9xhxfxwq2plxarxls9d2g35zgjfpj09s44gudn7f9qjnmzeqaes9jc9dvms8y6uz32ylhc2hq6julg0pgl65cmw826pszu8fwfw2cr839wtac4r2dfp6uqc2n53v23jff3jfv99as2exwpk63ktjszyfv6m6felmupqktuy0mjjx7zcdgsvvdu4mfsex7cy4eetq396ddakankk25hu8rshc5mg47h72x77cgn7lam8prfyvt0snerfpjrt7jg0svj9v39fsts54wd5kdarvg2t95yz0zj8h5ysk4tku6z8sn535rnzkhn4492ntnpkazzp49s7warcfprkhst5xeeudfmm92pmrtf2gghkxzrw0mpqaynvfnnug9ufzl4ge2jvjxw9duyex2h49afj6hs4vwmpzqnwwhlsqgzzfgvttvzgtqpy2gmg28ugcu8wn6stnzsnz7thfvn4z0r87clsrnf4zsvtucvpq3266mkgj68axzxw56xxpfm23qffp32y9tk0h9gec6kwdtt8njsenxftl9q3tgcc7wvz7pehgr8ua2dgm064je5585esn60ezad7lr2c0pqfvvekj7vew6452p69v389vp0yguln4tg38yjk4wew5u2nk5aspme0e6ucurz7lrj9kct38660yj4eykm \
        -o "$temporary/astropath.dump.age" "$temporary/astropath.dump"
      rm -- "$temporary/astropath.dump"

      key="db-backups/astropath/$stamp-$(sha256sum "$temporary/astropath.dump.age" | cut -c1-12).dump.age"
      aws --endpoint-url "$endpoint" s3 cp --only-show-errors --no-progress \
        "$temporary/astropath.dump.age" "s3://$R2_BUCKET/$key"
      uploaded="$(aws --endpoint-url "$endpoint" s3api head-object \
        --bucket "$R2_BUCKET" --key "$key" --query ContentLength --output text)"
      test "$uploaded" = "$(stat -c %s "$temporary/astropath.dump.age")"
      printf '%s %s\n' "$key" "$uploaded" > "$STATE_DIRECTORY/last-success.new"
      mv -- "$STATE_DIRECTORY/last-success.new" "$STATE_DIRECTORY/last-success"
    '';
  };
in
{
  systemd.services.astropath-db-backup = {
    description = "Encrypt and upload a Astropath PostgreSQL backup to R2";
    after = [ "network-online.target" "postgresql.target" "sops-install-secrets.service" ];
    requires = [ "postgresql.target" "sops-install-secrets.service" ];
    wants = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "/var/lib/astropath/local-postgres-active";
    serviceConfig = {
      Type = "oneshot";
      User = "astropath";
      Group = "astropath";
      Slice = "apps.slice";
      EnvironmentFile = config.sops.secrets."astropath/environment".path;
      ExecStart = "${backupCommand}/bin/astropath-db-backup";
      StateDirectory = "astropath-db-backup";
      StateDirectoryMode = "0700";
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      MemoryMax = "1G";
      TasksMax = 256;
    };
  };

  systemd.timers.astropath-db-backup = {
    description = "Daily Astropath PostgreSQL backup";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 03:15:00 UTC";
      Persistent = true;
      RandomizedDelaySec = "15m";
    };
  };
}
